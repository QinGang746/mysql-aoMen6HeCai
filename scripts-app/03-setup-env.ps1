# 03-setup-env.ps1 - 由 03-setup-env检查并安装环境.bat 调用
# 本文件为 UTF-8 带 BOM，勿用无 BOM 保存（否则中文在 Windows 里会乱码）
#
# 做的事：
#   1. 检查 Node.js（>=24）、JDK（>=21）、Android SDK（platform 37 + build-tools）
#   2. 缺什么就按配置用 winget / 官方下载安装（会先询问；--yes 自动确认）
#   3. 配置 JAVA_HOME / ANDROID_HOME / ANDROID_SDK_ROOT，并把 SDK 工具加进用户 PATH
#   4. 检查 iPhone 安装工具（iTunes/Apple 设备、Sideloadly），可选下载安装
#   5. 最后调用 01-build-apk.ps1 --check 复核
#
# 用法：
#   03-setup-env检查并安装环境.bat                  交互式：检查 + 安装缺失项
#   03-setup-env检查并安装环境.bat --check          只检查，不安装、不改环境变量
#   03-setup-env检查并安装环境.bat --yes            所有安装确认自动按 Y（慎用）
#
# 注意：
#   - 安装 JDK/Node/iTunes 可能弹 UAC；失败时右键 bat →「以管理员身份运行」。
#   - iPhone IPA 本身仍由 GitHub Actions 云构建生成，本脚本不负责生成 iOS 包。

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8; $OutputEncoding = [Text.Encoding]::UTF8 } catch {}
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}
try { Add-Type -AssemblyName System.IO.Compression.FileSystem } catch {}
$ProgressPreference = 'SilentlyContinue'

function Info($m) { Write-Host "      $m" }
function Ok($m)   { Write-Host "      [OK] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "      [提示] $m" -ForegroundColor Yellow }
function Fail($m) { Write-Host ''; Write-Host "[错误] $m" -ForegroundColor Red; exit 1 }

function Resolve-Dir([string]$p, [string]$base) {
  if (-not $p) { return '' }
  if (-not [IO.Path]::IsPathRooted($p)) { $p = Join-Path $base $p }
  return $p
}

# ---------------- 参数解析 ----------------
$ConfigPath = ''
$passArgs = @()
$i = 0
while ($i -lt $args.Count) {
  $a = [string]$args[$i]
  if ($a -eq '-ConfigPath' -and ($i + 1) -lt $args.Count) {
    $ConfigPath = [string]$args[$i + 1]; $i += 2; continue
  }
  $passArgs += $a
  $i++
}
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot '03-setup-env.config.json' }

$CheckOnly = $false
$Yes = $false
$SkipIos = $false
$rest = @()
foreach ($a in $passArgs) {
  if ($a -eq '--check') { $CheckOnly = $true }
  elseif ($a -eq '--yes') { $Yes = $true }
  elseif ($a -eq '--skip-ios') { $SkipIos = $true }
  else { $rest += $a }
}
if ($rest.Count -gt 0) { Fail "未知参数：$($rest -join ' ')（可用 --check / --yes / --skip-ios）" }
$DoInstall = -not $CheckOnly

Write-Host '==================================================' -ForegroundColor DarkGray
Write-Host '  澳门看板 App · 本地环境检查/安装' -ForegroundColor White
Write-Host '==================================================' -ForegroundColor DarkGray

# ---------------- 读取配置 ----------------
if (-not (Test-Path -LiteralPath $ConfigPath)) { Fail "找不到配置文件: $ConfigPath" }
try {
  $cfg = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
} catch {
  Fail "配置文件不是合法 JSON: $ConfigPath`n       $($_.Exception.Message)"
}

$AppDir = Resolve-Dir ([string]$cfg.appDir) $PSScriptRoot
if (-not $AppDir) { Fail '配置缺少 appDir（Capacitor App 工程目录）' }
if (-not (Test-Path -LiteralPath (Join-Path $AppDir 'package.json'))) {
  Fail "appDir 不是有效的 App 工程（缺 package.json）：$AppDir"
}

$TargetNode = if ($cfg.target -and $cfg.target.nodeMajor) { [int]$cfg.target.nodeMajor } else { 24 }
$TargetJava = if ($cfg.target -and $cfg.target.javaMajor) { [int]$cfg.target.javaMajor } else { 21 }
$CompileSdk = if ($cfg.target -and $cfg.target.compileSdk) { [int]$cfg.target.compileSdk } else { 37 }
$WingetSource = if ($cfg.wingetSource) { [string]$cfg.wingetSource } else { 'winget' }
$SetUserEnv = $true
if ($null -ne $cfg.setUserEnv) { $SetUserEnv = [bool]$cfg.setUserEnv }
$InstallNode = if ($cfg.install -and $null -ne $cfg.install.node) { [bool]$cfg.install.node } else { $true }
$InstallJava = if ($cfg.install -and $null -ne $cfg.install.java) { [bool]$cfg.install.java } else { $true }
$InstallSdk  = if ($cfg.install -and $null -ne $cfg.install.androidSdk) { [bool]$cfg.install.androidSdk } else { $true }
$InstallITunes = if ($cfg.install -and $null -ne $cfg.install.itunes) { [bool]$cfg.install.itunes } else { $true }
$InstallSideloadly = if ($cfg.install -and $null -ne $cfg.install.sideloadly) { [bool]$cfg.install.sideloadly } else { $true }

$Problems = New-Object 'System.Collections.Generic.List[string]'
function Add-Problem([string]$m) { $script:Problems.Add($m); Warn $m }

function Confirm([string]$q, [bool]$def = $true) {
  if ($script:Yes) { return $true }
  if ($script:CheckOnly) { return $false }
  $hint = if ($def) { '[Y/n]' } else { '[y/N]' }
  $ans = Read-Host "$q $hint"
  if (-not $ans) { return $def }
  return ($ans -match '^[Yy]')
}

$isAdmin = $false
try {
  $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
} catch {}
if (-not $isAdmin -and $DoInstall) {
  Warn '当前不是管理员。安装 JDK/Node/iTunes 时可能弹 UAC 或失败；失败请右键 bat →「以管理员身份运行」。'
}

# ---------------- 通用工具函数 ----------------
function Refresh-Path {
  $m = [Environment]::GetEnvironmentVariable('Path', 'Machine')
  $u = [Environment]::GetEnvironmentVariable('Path', 'User')
  $env:Path = (@($m, $u) | Where-Object { $_ }) -join ';'
}

function Get-JavaMajor([string]$exe) {
  $out = & cmd /c "`"$exe`" -version 2>&1"
  $line = [string]($out | Select-Object -First 1)
  if ($line -match 'version "(\d+)(?:\.(\d+))?') {
    $a = [int]$Matches[1]
    if ($a -eq 1 -and $Matches[2]) { return [int]$Matches[2] }
    return $a
  }
  return 0
}

function Get-NodeInfo {
  $cmd = Get-Command node -ErrorAction SilentlyContinue
  $path = ''
  if ($cmd -and $cmd.Source) { $path = $cmd.Source }
  elseif (Test-Path -LiteralPath "$env:ProgramFiles\nodejs\node.exe") { $path = "$env:ProgramFiles\nodejs\node.exe" }
  if (-not $path -or -not (Test-Path -LiteralPath $path)) { return $null }
  $out = & cmd /c "`"$path`" --version 2>&1"
  $v = ([string]($out | Select-Object -First 1)).Trim() -replace '^v', ''
  $major = 0
  if ($v -match '^(\d+)') { $major = [int]$Matches[1] }
  return [pscustomobject]@{ Path = $path; Version = $v; Major = $major }
}

function Find-JavaHome([int]$MinMajor) {
  $cands = New-Object 'System.Collections.Generic.List[string]'
  $cfgJava = [string]$script:cfg.javaHome
  if ($cfgJava) { $cands.Add((Resolve-Dir $cfgJava $PSScriptRoot)) }
  if ($env:JAVA_HOME) { $cands.Add($env:JAVA_HOME) }
  $pf = $env:ProgramFiles
  $pf86 = [Environment]::GetEnvironmentVariable('ProgramFiles(x86)')
  $local = $env:LOCALAPPDATA
  if ($pf)   { $cands.Add((Join-Path $pf 'Android\Android Studio\jbr')) }
  if ($pf86) { $cands.Add((Join-Path $pf86 'Android\Android Studio\jbr')) }
  if ($local) {
    $cands.Add((Join-Path $local 'Programs\Android Studio\jbr'))
    $cands.Add((Join-Path $local 'Android\Android Studio\jbr'))
  }
  $bases = @()
  if ($pf) {
    $bases += (Join-Path $pf 'Java')
    $bases += (Join-Path $pf 'Eclipse Adoptium')
    $bases += (Join-Path $pf 'Microsoft')
    $bases += (Join-Path $pf 'Amazon Corretto')
  }
  if ($local) { $bases += (Join-Path $local 'Programs\Eclipse Adoptium') }
  foreach ($base in $bases) {
    if ($base -and (Test-Path -LiteralPath $base)) {
      Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match 'jdk-?(21|22|23|24|25)' } |
        Sort-Object Name -Descending | ForEach-Object { $cands.Add($_.FullName) }
    }
  }
  $javaCmd = Get-Command java -ErrorAction SilentlyContinue
  if ($javaCmd -and $javaCmd.Source) {
    $bin = Split-Path -Parent $javaCmd.Source
    $cands.Add((Split-Path -Parent $bin))
  }

  $fallback = ''
  foreach ($c in $cands) {
    if (-not $c) { continue }
    $exe = Join-Path $c 'bin\java.exe'
    if (Test-Path -LiteralPath $exe) {
      $m = Get-JavaMajor $exe
      if ($m -ge $MinMajor) { return $c }
      if (-not $fallback) { $fallback = $c }
    }
  }
  return $fallback
}

function Find-AndroidSdk {
  $cands = New-Object 'System.Collections.Generic.List[string]'
  $cfgSdk = [string]$script:cfg.androidSdk
  if ($cfgSdk) { $cands.Add((Resolve-Dir $cfgSdk $PSScriptRoot)) }
  foreach ($e in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT)) { if ($e) { $cands.Add($e) } }
  if ($env:LOCALAPPDATA) { $cands.Add((Join-Path $env:LOCALAPPDATA 'Android\Sdk')) }
  if ($env:USERPROFILE)  { $cands.Add((Join-Path $env:USERPROFILE 'AppData\Local\Android\Sdk')) }
  foreach ($d in @('C:\Android\Sdk', 'D:\Android\Sdk', 'E:\Android\Sdk')) { $cands.Add($d) }
  foreach ($c in $cands) {
    if ($c -and (Test-Path -LiteralPath (Join-Path $c 'platforms'))) { return $c }
  }
  return ''
}

function Install-Winget([string]$Id, [string]$Source) {
  $wg = Get-Command winget -ErrorAction SilentlyContinue
  if (-not $wg) { return 127 }
  $ga = @('install', '--id', $Id, '--exact', '--silent',
          '--accept-package-agreements', '--accept-source-agreements')
  if ($Source) { $ga += @('--source', $Source) }
  Info "执行：winget $($ga -join ' ')"
  # 先把输出收进变量再打印，避免把 winget 输出当成函数返回值
  $out = & winget @ga
  if ($out) { $out | ForEach-Object { Write-Host $_ } }
  return [int]$LASTEXITCODE
}

function Test-ZipFile([string]$Path) {
  if (-not (Test-Path -LiteralPath $Path)) { return $false }
  try {
    $fs = [IO.File]::OpenRead($Path)
    $b = New-Object byte[] 4
    [void]$fs.Read($b, 0, 4)
    $fs.Close()
    if (-not ($b[0] -eq 0x50 -and $b[1] -eq 0x4B)) { return $false }
    $z = [IO.Compression.ZipFile]::OpenRead($Path)
    $null = $z.Entries.Count
    $z.Dispose()
    return $true
  } catch { return $false }
}

function Get-DownloadCacheDir {
  $d = Resolve-Dir ([string]$script:cfg.downloadDir) $PSScriptRoot
  if (-not $d) { $d = Join-Path $PSScriptRoot 'downloads' }
  New-Item -ItemType Directory -Force -Path $d | Out-Null
  return $d
}

function Write-Sha256Sidecar([string]$Path) {
  try {
    $hash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpper()
    $leaf = Split-Path -Leaf $Path
    [IO.File]::WriteAllText("$Path.sha256", ("{0}  {1}`n" -f $hash, $leaf), (New-Object Text.UTF8Encoding $false))
  } catch {}
}

function Test-Sha256Sidecar([string]$Path) {
  $sidecar = "$Path.sha256"
  if (-not (Test-Path -LiteralPath $sidecar)) { return $true }  # 没有 sidecar 不阻断
  try {
    $line = Get-Content -LiteralPath $sidecar -Raw -Encoding UTF8
    if ($line -match '^([0-9A-Fa-f]{64})') {
      return ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ieq $Matches[1])
    }
  } catch {}
  return $false
}

function Get-RemoteFile([string]$Url, [string]$OutFile, [int]$Attempts = 3, [string]$Kind = 'zip') {
  $expected = 0
  try {
    $h = Invoke-WebRequest -Uri $Url -Method Head -UseBasicParsing -TimeoutSec 30
    if ($h.Headers['Content-Length']) {
      $expected = [int64](@($h.Headers['Content-Length'])[0])
    }
  } catch {}

  for ($i = 1; $i -le $Attempts; $i++) {
    if (Test-Path -LiteralPath $OutFile) { Remove-Item -LiteralPath $OutFile -Force }
    Info "下载（第 $i/$Attempts 次）：$Url"
    $downloaded = $false
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
      # Windows 自带 curl 用 Schannel，公司网络下吊销检查会报 CRYPT_E_NO_REVOCATION_CHECK，
      # 用 --ssl-no-revoke 关闭吊销检查（仍然校验证书链）。
      & $curl.Source -L --http1.1 --fail --retry 2 --retry-delay 2 --connect-timeout 30 `
          --ssl-no-revoke --progress-bar -o $OutFile $Url
      $rc = $LASTEXITCODE
      if ($rc -eq 0) { $downloaded = $true }
      else { Warn "curl 退出码 $rc，改用 Invoke-WebRequest 重试" }
    }
    if (-not $downloaded) {
      if (Test-Path -LiteralPath $OutFile) { Remove-Item -LiteralPath $OutFile -Force }
      try {
        Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing -TimeoutSec 900
        $downloaded = $true
      } catch {
        Warn "Invoke-WebRequest 失败：$($_.Exception.Message)"
      }
    }
    if (-not $downloaded) { continue }
    if (-not (Test-Path -LiteralPath $OutFile)) { Warn '下载文件没有生成'; continue }
    $size = (Get-Item -LiteralPath $OutFile).Length
    Info "已下载：$([math]::Round($size / 1MB, 1)) MB"
    if ($expected -gt 0 -and $size -ne $expected) {
      Warn "大小不匹配（$size / 期望 $expected），重试"
      continue
    }
    if ($Kind -eq 'zip') {
      if (-not (Test-ZipFile $OutFile)) {
        Warn '压缩包不完整或损坏（zip 目录无法读取），重试'
        continue
      }
    } else {
      if ((Get-Item -LiteralPath $OutFile).Length -lt 1MB) {
        Warn '下载文件过小，可能不完整，重试'
        continue
      }
    }
    return $true
  }
  return $false
}

function Download-CmdlineTools([string]$Sdk) {
  $urls = @()
  if ($cfg.cmdlineToolsUrl) { $urls += [string]$cfg.cmdlineToolsUrl }
  $urls += @(
    'https://dl.google.com/android/repository/commandlinetools-win-13114758_latest.zip',
    'https://dl.google.com/android/repository/commandlinetools-win-12700392_latest.zip',
    'https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip'
  )
  $url = ''
  foreach ($u in $urls) {
    if (-not $u) { continue }
    try {
      $r = Invoke-WebRequest -Uri $u -Method Head -UseBasicParsing -TimeoutSec 30
      if ($r.StatusCode -eq 200) { $url = $u; break }
    } catch {}
  }
  if (-not $url) { throw '找不到可用的 Android 命令行工具下载地址（网络不可达 dl.google.com）' }

  $cacheDir = Get-DownloadCacheDir
  $fileName = $url.Substring($url.LastIndexOf('/') + 1)
  $zip = Join-Path $cacheDir $fileName
  $ext = Join-Path $env:TEMP ("cmdline-tools-{0}" -f $PID)

  if ((Test-Path -LiteralPath $zip) -and (Test-ZipFile $zip) -and (Test-Sha256Sidecar $zip)) {
    Info "使用缓存：$zip"
    if (-not (Test-Path -LiteralPath "$zip.sha256")) { Write-Sha256Sidecar $zip }
  } else {
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
    $part = "$zip.part"
    Info "下载 Android 命令行工具：$url"
    if (-not (Get-RemoteFile $url $part 3 'zip')) {
      Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue
      throw '下载不完整（多次重试仍失败）。请检查网络/代理后重试，或手动下载 Android command-line tools'
    }
    Move-Item -LiteralPath $part -Destination $zip -Force
    Write-Sha256Sidecar $zip
    Ok "已缓存：$zip"
  }
  if (Test-Path -LiteralPath $ext) { Remove-Item -LiteralPath $ext -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $ext | Out-Null
  try {
    Expand-Archive -LiteralPath $zip -DestinationPath $ext -Force
  } catch {
    Warn "Expand-Archive 失败：$($_.Exception.Message)，改用 tar 解压"
    $tar = Get-Command tar.exe -ErrorAction SilentlyContinue
    if (-not $tar) { throw '解压失败：既不能 Expand-Archive，也没有 tar.exe' }
    & $tar.Source -xf $zip -C $ext
    if ($LASTEXITCODE -ne 0) { throw "tar 解压失败（退出码 $LASTEXITCODE）" }
  }
  $src = Join-Path $ext 'cmdline-tools'
  if (-not (Test-Path -LiteralPath $src)) { throw '命令行工具压缩包结构异常' }

  $parent = Join-Path $Sdk 'cmdline-tools'
  New-Item -ItemType Directory -Force -Path $parent | Out-Null
  $dest = Join-Path $parent 'latest'
  if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force }
  Move-Item -LiteralPath $src -Destination $dest
  Remove-Item -LiteralPath $ext -Recurse -Force -ErrorAction SilentlyContinue
  return (Join-Path $dest 'bin\sdkmanager.bat')
}

function Ensure-SdkManager([string]$Sdk) {
  $sm = Join-Path $Sdk 'cmdline-tools\latest\bin\sdkmanager.bat'
  if (Test-Path -LiteralPath $sm) { return $sm }
  $parent = Join-Path $Sdk 'cmdline-tools'
  if (Test-Path -LiteralPath $parent) {
    $found = Get-ChildItem -LiteralPath $parent -Recurse -Filter 'sdkmanager.bat' -ErrorAction SilentlyContinue |
      Select-Object -First 1
    if ($found) { return $found.FullName }
  }
  return (Download-CmdlineTools $Sdk)
}

function Get-AndroidPlatformDir([string]$Sdk, [int]$Api) {
  if (-not $Sdk) { return '' }
  foreach ($name in @("android-$Api", "android-$Api.0")) {
    $p = Join-Path $Sdk "platforms\$name"
    if (Test-Path -LiteralPath $p) { return $p }
  }
  $base = Join-Path $Sdk 'platforms'
  if (Test-Path -LiteralPath $base) {
    $cand = Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -match "^android-$Api(\.\d+)?$" } |
      Sort-Object Name -Descending | Select-Object -First 1
    if ($cand) { return $cand.FullName }
  }
  return ''
}

function Get-AndroidPlatformPackage([string]$SdkManager, [string]$Sdk, [int]$Api) {
  $listCmd = "`"$SdkManager`" --sdk_root=`"$Sdk`" --list 2>&1"
  $listOut = & cmd /c $listCmd
  $text = ($listOut | Out-String)
  $pkgs = [regex]::Matches($text, "platforms;android-$Api(?:\.\d+)?(?=\s)") |
    ForEach-Object { $_.Value } | Sort-Object -Unique
  if ($pkgs -contains "platforms;android-$Api")   { return "platforms;android-$Api" }
  if ($pkgs -contains "platforms;android-$Api.0") { return "platforms;android-$Api.0" }
  $pick = $pkgs | Where-Object { $_ -match "^platforms;android-$Api\.\d+$" } |
    Sort-Object { [version]($_ -replace '^platforms;android-', '') } -Descending |
    Select-Object -First 1
  if ($pick) { return $pick }
  return "platforms;android-$Api.0"
}

function Accept-AndroidLicenses([string]$Sdk, [string]$SdkManager) {
  Info '接受 Android SDK 许可协议...'
  $yesFile = Join-Path $env:TEMP ("android-yes-{0}.txt" -f $PID)
  $lines = New-Object 'System.Collections.Generic.List[string]'
  1..300 | ForEach-Object { $lines.Add('y') }
  [IO.File]::WriteAllLines($yesFile, $lines, (New-Object Text.UTF8Encoding $false))
  $cmd = "type `"$yesFile`" | `"$SdkManager`" --sdk_root=`"$Sdk`" --licenses"
  & cmd /c $cmd | Out-Host
  $rc = $LASTEXITCODE
  Remove-Item -LiteralPath $yesFile -Force -ErrorAction SilentlyContinue
  return [int]$rc
}

function Install-AndroidPackages([string]$Sdk, [string]$SdkManager) {
  $licRc = Accept-AndroidLicenses $Sdk $SdkManager
  if ($licRc -ne 0) { Warn "接受许可证返回码 $licRc（继续尝试安装）" }

  $platformPkg = Get-AndroidPlatformPackage $SdkManager $Sdk $CompileSdk
  Info "平台包：$platformPkg"

  $listCmd = "`"$SdkManager`" --sdk_root=`"$Sdk`" --list 2>&1"
  $listOut = & cmd /c $listCmd
  $text = ($listOut | Out-String)
  $btVersions = [regex]::Matches($text, 'build-tools;(\d+\.\d+\.\d+)') |
    ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
  $bt = $btVersions | Where-Object { $_ -like "$CompileSdk.*" } |
    Sort-Object { [version]$_ } -Descending | Select-Object -First 1
  if (-not $bt) {
    $bt = $btVersions | Sort-Object { [version]$_ } -Descending | Select-Object -First 1
    if ($bt) { Warn "没有找到 build-tools $CompileSdk.x，改用 $bt" }
  }
  $pkgs = @('platform-tools', $platformPkg)
  if ($bt) { $pkgs += "build-tools;$bt" }

  Info "安装/更新 SDK 包：$($pkgs -join ' / ')"
  & $SdkManager --sdk_root="$Sdk" @pkgs | Out-Host
  return [int]$LASTEXITCODE
}

function Backup-UserEnv {
  $dir = Resolve-Dir ([string]$cfg.backupDir) $PSScriptRoot
  if (-not $dir) { $dir = Join-Path $PSScriptRoot 'env-backup' }
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
  $obj = [ordered]@{
    timestamp       = (Get-Date).ToString('s')
    userPath        = [Environment]::GetEnvironmentVariable('Path', 'User')
    JAVA_HOME       = [Environment]::GetEnvironmentVariable('JAVA_HOME', 'User')
    ANDROID_HOME    = [Environment]::GetEnvironmentVariable('ANDROID_HOME', 'User')
    ANDROID_SDK_ROOT = [Environment]::GetEnvironmentVariable('ANDROID_SDK_ROOT', 'User')
  }
  $file = Join-Path $dir ("env-backup-$stamp.json")
  [IO.File]::WriteAllText($file, ($obj | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false))
  Ok "已备份用户环境变量：$file"
}

function Add-UserPathEntries([string[]]$entries) {
  $up = [Environment]::GetEnvironmentVariable('Path', 'User')
  $parts = @()
  if ($up) { $parts = @($up -split ';' | Where-Object { $_ -and $_.Trim() }) }
  foreach ($e in $entries) {
    if (-not $e) { continue }
    $exists = $parts | Where-Object { $_.TrimEnd('\') -ieq $e.TrimEnd('\') }
    if (-not $exists) { $parts += $e }
  }
  [Environment]::SetEnvironmentVariable('Path', ($parts -join ';'), 'User')
}

function Find-ITunes {
  foreach ($p in @(
      "$env:ProgramFiles\iTunes\iTunes.exe",
      "${env:ProgramFiles(x86)}\iTunes\iTunes.exe")) {
    if ($p -and (Test-Path -LiteralPath $p)) { return $p }
  }
  return ''
}
function Find-AppleDevices {
  try {
    $p = Get-AppxPackage -Name 'AppleInc.AppleDevices' -ErrorAction SilentlyContinue
    if ($p) { return $p.PackageFullName }
  } catch {}
  return ''
}
function Find-Sideloadly {
  foreach ($p in @(
      "$env:ProgramFiles\Sideloadly\Sideloadly.exe",
      "${env:ProgramFiles(x86)}\Sideloadly\Sideloadly.exe",
      "$env:LOCALAPPDATA\Programs\Sideloadly\Sideloadly.exe",
      "$env:LOCALAPPDATA\Sideloadly\Sideloadly.exe",
      "$env:APPDATA\Sideloadly\Sideloadly.exe")) {
    if ($p -and (Test-Path -LiteralPath $p)) { return $p }
  }
  $cmd = Get-Command Sideloadly -ErrorAction SilentlyContinue
  if ($cmd -and $cmd.Source) { return $cmd.Source }
  $keys = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*')
  foreach ($k in $keys) {
    $items = Get-ItemProperty $k -ErrorAction SilentlyContinue |
      Where-Object { $_.DisplayName -like '*Sideloadly*' }
    foreach ($it in $items) {
      if ($it.InstallLocation) {
        $exe = Join-Path $it.InstallLocation 'Sideloadly.exe'
        if (Test-Path -LiteralPath $exe) { return $exe }
      }
      if ($it.DisplayIcon) {
        $icon = ([string]$it.DisplayIcon).Trim('"')
        if ($icon -match '^([^,]+\.exe)') { $icon = $Matches[1] }
        if (Test-Path -LiteralPath $icon) { return $icon }
      }
    }
  }
  return ''
}

# ============================================================================
# 1. Node.js
# ============================================================================
Write-Host ''
Write-Host '[1/5] Node.js' -ForegroundColor Cyan
$node = Get-NodeInfo
if ($node -and $node.Major -ge $TargetNode) {
  Ok "Node.js $($node.Version)（$($node.Path)）"
} else {
  if ($node) { Warn "Node.js 版本过低：$($node.Version)，需要 >= $TargetNode" }
  else { Warn '未安装 Node.js' }
  if ($DoInstall -and $InstallNode) {
    if (Confirm "是否用 winget 安装 Node.js LTS（>= $TargetNode）？" $true) {
      $rc = Install-Winget 'OpenJS.NodeJS.LTS' $WingetSource
      Refresh-Path
      if ($rc -ne 0) { Warn "winget 安装 Node 返回码 $rc" }
    }
  }
  $node = Get-NodeInfo
  if ($node -and $node.Major -ge $TargetNode) {
    Ok "Node.js $($node.Version)（$($node.Path)）"
  } else {
    Add-Problem "Node.js 不可用（需要 >= $TargetNode）。可手动安装：https://nodejs.org/"
  }
}

# ============================================================================
# 2. JDK
# ============================================================================
Write-Host ''
Write-Host "[2/5] JDK >= $TargetJava" -ForegroundColor Cyan
$JavaHome = Find-JavaHome $TargetJava
$JavaMajor = 0
if ($JavaHome) {
  $JavaExe = Join-Path $JavaHome 'bin\java.exe'
  if (Test-Path -LiteralPath $JavaExe) { $JavaMajor = Get-JavaMajor $JavaExe }
}
if ($JavaHome -and $JavaMajor -ge $TargetJava) {
  Ok "JDK $JavaMajor（$JavaHome）"
} else {
  if ($JavaHome) { Warn "JDK 版本过低：Java $JavaMajor（$JavaHome），需要 >= $TargetJava" }
  else { Warn '未找到 JDK' }
  if ($DoInstall -and $InstallJava) {
    if (Confirm "是否用 winget 安装 Eclipse Temurin JDK $TargetJava？" $true) {
      $rc = Install-Winget "EclipseAdoptium.Temurin.$TargetJava.JDK" $WingetSource
      Refresh-Path
      if ($rc -ne 0) {
        Warn "Temurin 安装返回码 $rc，尝试 Microsoft OpenJDK $TargetJava"
        $rc = Install-Winget "Microsoft.OpenJDK.$TargetJava" $WingetSource
        Refresh-Path
      }
      if ($rc -ne 0) { Warn "winget 安装 JDK 返回码 $rc" }
    }
  }
  $JavaHome = Find-JavaHome $TargetJava
  if ($JavaHome) {
    $JavaExe = Join-Path $JavaHome 'bin\java.exe'
    $JavaMajor = Get-JavaMajor $JavaExe
  }
  if ($JavaHome -and $JavaMajor -ge $TargetJava) {
    Ok "JDK $JavaMajor（$JavaHome）"
  } else {
    Add-Problem "JDK 不可用（需要 >= $TargetJava）。可手动安装：https://adoptium.net/"
  }
}

# ============================================================================
# 3. Android SDK
# ============================================================================
Write-Host ''
Write-Host "[3/5] Android SDK（platform $CompileSdk）" -ForegroundColor Cyan
$Sdk = Find-AndroidSdk
if (-not $Sdk) {
  $cfgSdk = [string]$cfg.androidSdk
  if ($cfgSdk) { $Sdk = Resolve-Dir $cfgSdk $PSScriptRoot }
  elseif ($env:LOCALAPPDATA) { $Sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
}
$PlatformDir = Get-AndroidPlatformDir $Sdk $CompileSdk
$PlatformOk = [bool]$PlatformDir
$AdbOk = $Sdk -and (Test-Path -LiteralPath (Join-Path $Sdk 'platform-tools\adb.exe'))

if ($PlatformOk -and $AdbOk) {
  Ok "Android SDK（$Sdk）"
} else {
  if ($Sdk -and (Test-Path -LiteralPath $Sdk)) {
    Warn "Android SDK 不完整：$Sdk（platform $CompileSdk / platform-tools）"
  } else {
    Warn "未找到 Android SDK，将安装到：$Sdk"
  }
  if ($DoInstall -and $InstallSdk) {
    if (Confirm "是否下载并安装 Android SDK（platform $CompileSdk + build-tools + platform-tools）？" $true) {
      try {
        if (-not $JavaHome) { throw '安装 Android SDK 需要 JDK，请先解决 JDK 问题' }
        $env:JAVA_HOME = $JavaHome
        $env:Path = (Join-Path $JavaHome 'bin') + ';' + $env:Path
        New-Item -ItemType Directory -Force -Path $Sdk | Out-Null
        $sm = Ensure-SdkManager $Sdk
        $rc = Install-AndroidPackages $Sdk $sm
        if ($rc -ne 0) { throw "sdkmanager 安装失败（退出码 $rc）" }
      } catch {
        Warn "Android SDK 安装失败：$($_.Exception.Message)"
      }
    }
  }
  $PlatformDir = Get-AndroidPlatformDir $Sdk $CompileSdk
  $PlatformOk = [bool]$PlatformDir
  $AdbOk = $Sdk -and (Test-Path -LiteralPath (Join-Path $Sdk 'platform-tools\adb.exe'))
  if ($PlatformOk -and $AdbOk) {
    Ok "Android SDK（$Sdk）"
  } else {
    Add-Problem "Android SDK 不可用（需要 platforms\android-$CompileSdk 或 android-$CompileSdk.0）。可安装 Android Studio 或用本脚本重试"
  }
}

# ============================================================================
# 4. 环境变量
# ============================================================================
Write-Host ''
Write-Host '[4/5] 环境变量' -ForegroundColor Cyan
if ($CheckOnly) {
  Info '检查模式：不修改环境变量'
} else {
  $javaReady = $JavaHome -and $JavaMajor -ge $TargetJava
  $sdkReady = $PlatformOk -and $AdbOk
  if (-not $javaReady -and -not $sdkReady) {
    Warn 'JDK 和 Android SDK 都不可用，跳过环境变量配置'
  } else {
    if ($SetUserEnv) { Backup-UserEnv }

    if ($javaReady) {
      $env:JAVA_HOME = $JavaHome
      $env:Path = (Join-Path $JavaHome 'bin') + ';' + $env:Path
      if ($SetUserEnv) { [Environment]::SetEnvironmentVariable('JAVA_HOME', $JavaHome, 'User') }
      Ok "JAVA_HOME=$JavaHome"
    } else {
      Warn 'JDK 不可用，跳过 JAVA_HOME'
    }

    if ($sdkReady) {
      $env:ANDROID_HOME = $Sdk
      $env:ANDROID_SDK_ROOT = $Sdk
      $platTools = Join-Path $Sdk 'platform-tools'
      $cmdTools = Join-Path $Sdk 'cmdline-tools\latest\bin'
      foreach ($p in @($platTools, $cmdTools)) {
        if ((Test-Path -LiteralPath $p) -and ($env:Path -notlike "*$p*")) { $env:Path += ";$p" }
      }
      if ($SetUserEnv) {
        [Environment]::SetEnvironmentVariable('ANDROID_HOME', $Sdk, 'User')
        [Environment]::SetEnvironmentVariable('ANDROID_SDK_ROOT', $Sdk, 'User')
        Add-UserPathEntries @($platTools, $cmdTools)
      }
      Ok "ANDROID_HOME=$Sdk"
    } else {
      Warn 'Android SDK 不完整，跳过 ANDROID_HOME / SDK PATH（避免继续指向空目录）'
    }

    if ($SetUserEnv) {
      Info '新开的命令行/双击 bat 会生效；当前窗口也已设置。'
    } else {
      Warn 'setUserEnv=false，只设置当前进程；需要持久化请手动配置'
    }
  }
}

# ============================================================================
# 5. iPhone 安装工具（可选）
# ============================================================================
Write-Host ''
Write-Host '[5/5] iPhone 安装工具（iTunes/Apple 设备、Sideloadly）' -ForegroundColor Cyan
if ($SkipIos) {
  Info '已跳过 iPhone 安装工具检查（--skip-ios）'
} else {
$iTunes = Find-ITunes
$appleDev = Find-AppleDevices
if ($iTunes) {
  Ok "iTunes：$iTunes"
} elseif ($appleDev) {
  Ok '已安装「Apple 设备」App'
} else {
  Warn '未检测到 iTunes 或「Apple 设备」App'
  if ($DoInstall -and $InstallITunes) {
    if (Confirm '是否用 winget 安装 iTunes？' $true) {
      $rc = Install-Winget 'Apple.iTunes' $WingetSource
      if ($rc -ne 0) { Warn "iTunes 安装返回码 $rc；可手动从 apple.com 下载" }
    }
  }
}

$side = Find-Sideloadly
if ($side) {
  Ok "Sideloadly：$side"
} else {
  Warn '未检测到 Sideloadly'
  if ($DoInstall -and $InstallSideloadly) {
    if (Confirm '是否下载并运行 Sideloadly 安装程序？' $true) {
      try {
        $cacheDir = Get-DownloadCacheDir
        $exe = Join-Path $cacheDir 'SideloadlySetup64.exe'
        if ((Test-Path -LiteralPath $exe) -and ((Get-Item -LiteralPath $exe).Length -gt 40MB) -and (Test-Sha256Sidecar $exe)) {
          Info "使用缓存：$exe"
          if (-not (Test-Path -LiteralPath "$exe.sha256")) { Write-Sha256Sidecar $exe }
        } else {
          if (Test-Path -LiteralPath $exe) { Remove-Item -LiteralPath $exe -Force }
          $part = "$exe.part"
          Info '下载 https://sideloadly.io/SideloadlySetup64.exe ...'
          if (-not (Get-RemoteFile 'https://sideloadly.io/SideloadlySetup64.exe' $part 3 'file')) {
            Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue
            throw 'Sideloadly 安装包下载失败'
          }
          Move-Item -LiteralPath $part -Destination $exe -Force
          Write-Sha256Sidecar $exe
          Ok "已缓存：$exe"
        }
        $sig = Get-AuthenticodeSignature $exe
        if ($sig.Status -ne 'Valid') { Warn "安装包签名状态：$($sig.Status)（请确认来源为 sideloadly.io）" }
        Info "运行安装程序：$exe"
        Start-Process -FilePath $exe -Wait
        $side = Find-Sideloadly
        if ($side) { Ok "Sideloadly：$side" } else { Warn '安装程序已结束，但没检测到 Sideloadly，请手动完成安装' }
      } catch {
        Warn "Sideloadly 下载/安装失败：$($_.Exception.Message)"
        Info '可手动下载：https://sideloadly.io/'
      }
    }
  }
}
}

# ============================================================================
# 复核：调用 01-build-apk.ps1 --check
# ============================================================================
if (-not $CheckOnly -and $Problems.Count -eq 0) {
  $checkPs1 = Join-Path $PSScriptRoot '01-build-apk.ps1'
  if (Test-Path -LiteralPath $checkPs1) {
    Write-Host ''
    Write-Host '[复核] 01-build-apk.ps1 --check' -ForegroundColor Cyan
    & powershell -NoProfile -ExecutionPolicy Bypass -File $checkPs1 `
        -ConfigPath (Join-Path $PSScriptRoot '01-build-apk.config.json') --check
    if ($LASTEXITCODE -ne 0) {
      Add-Problem '01-build-apk.ps1 --check 未通过（看上面输出）'
    }
  }
}

# ============================================================================
# 汇总
# ============================================================================
Write-Host ''
Write-Host '==================================================' -ForegroundColor DarkGray
if ($Problems.Count -gt 0) {
  Write-Host "  环境未就绪（$($Problems.Count) 项问题）" -ForegroundColor Yellow
  Write-Host '==================================================' -ForegroundColor DarkGray
  foreach ($p in $Problems) { Write-Host "  - $p" -ForegroundColor Yellow }
  exit 1
}

Write-Host '  构建环境就绪' -ForegroundColor Green
Write-Host '==================================================' -ForegroundColor DarkGray

if (-not $CheckOnly) {
  Info "下一步：双击 01-build-apk打包APK.bat 打 Android APK"
  Info "iPhone：IPA 由 GitHub Actions 构建，用 Sideloadly 安装（见 02-ios-cloud-build.md）"
}
exit 0
