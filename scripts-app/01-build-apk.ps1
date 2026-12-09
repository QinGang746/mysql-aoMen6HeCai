# 01-build-apk.ps1 - 由 01-build-apk打包APK.bat 调用
# 本文件为 UTF-8 带 BOM，勿用无 BOM 保存（否则中文在 Windows 里会乱码）
#
# 做的事：
#   1. 读取 01-build-apk.config.json（App 工程目录 / JDK / Android SDK / 输出目录）
#   2. 检查 Java、Android SDK、npm、Gradle wrapper（--check 只做这一步）
#   3. 需要时 npm install，然后 npm run sync:android（可用 serverUrl 覆盖服务器地址）
#   4. 调 gradlew assembleDebug / assembleRelease
#   5. 把 APK 复制到输出目录（按时间戳命名、不覆盖旧包），可选写 .sha256
#
# 用法：
#   01-build-apk打包APK.bat                        按配置打包（默认只打 debug）
#   01-build-apk打包APK.bat --check                只检查环境，不构建
#   01-build-apk打包APK.bat --release              只打 release（需签名配置）
#   01-build-apk打包APK.bat --debug                只打 debug
#   01-build-apk打包APK.bat --both                 同时打 debug + release
#   01-build-apk打包APK.bat --no-sync              跳过 npm run sync:android
#   01-build-apk打包APK.bat --clean                构建前先 gradlew clean
#   01-build-apk打包APK.bat --output "D:\其它目录"  临时覆盖输出目录

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8; $OutputEncoding = [Text.Encoding]::UTF8 } catch {}

function Info($m) { Write-Host "      $m" }
function Ok($m)   { Write-Host "      [OK] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "      [提示] $m" -ForegroundColor Yellow }
function Fail($m) { Write-Host ''; Write-Host "[错误] $m" -ForegroundColor Red; exit 1 }

function Resolve-Dir([string]$p, [string]$base) {
  if (-not $p) { return '' }
  if (-not [IO.Path]::IsPathRooted($p)) { $p = Join-Path $base $p }
  return $p
}

function Get-NonClobberName([string]$dir, [string]$name) {
  $target = Join-Path $dir $name
  if (-not (Test-Path -LiteralPath $target)) { return $target }
  $base = [IO.Path]::GetFileNameWithoutExtension($name)
  $ext  = [IO.Path]::GetExtension($name)
  $n = 2
  while (Test-Path -LiteralPath (Join-Path $dir ("{0}-v{1}{2}" -f $base, $n, $ext))) { $n++ }
  return Join-Path $dir ("{0}-v{1}{2}" -f $base, $n, $ext)
}

# ---------------- 参数解析（不用 param 块，避免 --xxx 被 PowerShell 当成自己的参数） ----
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
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot '01-build-apk.config.json' }

$CheckOnly = $false
$VariantFlag = ''
$SkipSync = $false
$DoClean = $false
$OutputOverride = ''
$rest = @()
for ($j = 0; $j -lt $passArgs.Count; $j++) {
  $a = [string]$passArgs[$j]
  if ($a -eq '--check') { $CheckOnly = $true }
  elseif ($a -eq '--release') { $VariantFlag = 'release' }
  elseif ($a -eq '--debug') { $VariantFlag = 'debug' }
  elseif ($a -eq '--both') { $VariantFlag = 'both' }
  elseif ($a -eq '--no-sync') { $SkipSync = $true }
  elseif ($a -eq '--clean') { $DoClean = $true }
  elseif ($a -eq '--output') {
    if (($j + 1) -ge $passArgs.Count) { Fail '--output 后面要跟输出目录' }
    $j++; $OutputOverride = [string]$passArgs[$j]
  }
  else { $rest += $a }
}
if ($rest.Count -gt 0) { Fail "未知参数：$($rest -join ' ')（可用 --check / --debug / --release / --both / --no-sync / --clean / --output <目录>）" }

Write-Host '==================================================' -ForegroundColor DarkGray
Write-Host '  澳门看板 App · 一键打包 APK' -ForegroundColor White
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
$AndroidDir = Join-Path $AppDir 'android'
$Gradlew = Join-Path $AndroidDir 'gradlew.bat'

$OutputDir = if ($OutputOverride) { Resolve-Dir $OutputOverride $PSScriptRoot }
             elseif ($cfg.outputDir) { Resolve-Dir ([string]$cfg.outputDir) $PSScriptRoot }
             else { Fail '配置缺少 outputDir（APK 输出目录），也可用 --output 指定' }

$NamePattern = if ($cfg.namePattern) { [string]$cfg.namePattern } else { '数据看板-{versionName}-{variant}-{stamp}.apk' }
$WriteSha = $true
if ($null -ne $cfg.writeSha256) { $WriteSha = [bool]$cfg.writeSha256 }
$ServerUrl = [string]$cfg.serverUrl

$cfgJavaHome = [string]$cfg.javaHome
$cfgAndroidSdk = [string]$cfg.androidSdk
$MinJava = if ($cfg.minJavaMajor) { [int]$cfg.minJavaMajor } else { 21 }
$AllowLowerJava = [bool]$cfg.allowLowerJava
$AutoInstall = $true
if ($null -ne $cfg.autoInstall) { $AutoInstall = [bool]$cfg.autoInstall }

$doSync = $true
if ($null -ne $cfg.syncBeforeBuild) { $doSync = [bool]$cfg.syncBeforeBuild }
if ($SkipSync) { $doSync = $false }

$cleanCfg = $false
if ($null -ne $cfg.cleanBeforeBuild) { $cleanCfg = [bool]$cfg.cleanBeforeBuild }
$DoClean = $DoClean -or $cleanCfg

$doDebug = $false
$doRelease = $false
if ($VariantFlag -eq 'debug')       { $doDebug = $true }
elseif ($VariantFlag -eq 'release') { $doRelease = $true }
elseif ($VariantFlag -eq 'both')    { $doDebug = $true; $doRelease = $true }
else {
  if ($cfg.build) {
    if ($null -ne $cfg.build.debug)   { $doDebug = [bool]$cfg.build.debug }
    if ($null -ne $cfg.build.release) { $doRelease = [bool]$cfg.build.release }
  } else {
    $doDebug = $true
  }
}
if (-not $doDebug -and -not $doRelease -and -not $CheckOnly) {
  Fail '没有要构建的包：配置 build.debug/build.release 都是 false，请加 --debug 或 --release'
}

# ---------------- 版本信息 ----------------
$VersionName = '1.0'
$VersionCode = '1'
$bgPath = Join-Path $AndroidDir 'app\build.gradle'
if (Test-Path -LiteralPath $bgPath) {
  $bg = Get-Content -LiteralPath $bgPath -Raw -Encoding UTF8
  if ($bg -match 'versionName\s+"([^"]+)"') { $VersionName = $Matches[1] }
  if ($bg -match 'versionCode\s+(\d+)')     { $VersionCode = $Matches[1] }
}
$CompileSdk = ''
$varsPath = Join-Path $AndroidDir 'variables.gradle'
if (Test-Path -LiteralPath $varsPath) {
  $vars = Get-Content -LiteralPath $varsPath -Raw -Encoding UTF8
  if ($vars -match 'compileSdkVersion\s*=\s*(\d+)') { $CompileSdk = $Matches[1] }
}

# ---------------- 环境检查 ----------------
$issues = New-Object 'System.Collections.Generic.List[string]'
function Report-Problem([string]$m) {
  if ($script:CheckOnly) { Warn $m; $script:issues.Add($m) }
  else { Fail $m }
}

function Find-JavaHome {
  $cands = New-Object 'System.Collections.Generic.List[string]'
  if ($script:cfgJavaHome) { $cands.Add((Resolve-Dir $script:cfgJavaHome $PSScriptRoot)) }
  if ($env:JAVA_HOME) { $cands.Add($env:JAVA_HOME) }
  $pf   = $env:ProgramFiles
  $pf86 = [Environment]::GetEnvironmentVariable('ProgramFiles(x86)')
  $local = $env:LOCALAPPDATA
  if ($pf)    { $cands.Add((Join-Path $pf 'Android\Android Studio\jbr')) }
  if ($pf86)  { $cands.Add((Join-Path $pf86 'Android\Android Studio\jbr')) }
  if ($local) {
    $cands.Add((Join-Path $local 'Programs\Android Studio\jbr'))
    $cands.Add((Join-Path $local 'Android\Android Studio\jbr'))
  }
  $javaBases = @()
  if ($pf) {
    $javaBases += (Join-Path $pf 'Java')
    $javaBases += (Join-Path $pf 'Eclipse Adoptium')
  }
  foreach ($base in $javaBases) {
    if ($base -and (Test-Path -LiteralPath $base)) {
      Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | ForEach-Object { $cands.Add($_.FullName) }
    }
  }
  $javaCmd = Get-Command java -ErrorAction SilentlyContinue
  if ($javaCmd -and $javaCmd.Source) {
    $bin = Split-Path -Parent $javaCmd.Source
    $cands.Add((Split-Path -Parent $bin))
  }
  foreach ($c in $cands) {
    if ($c -and (Test-Path -LiteralPath (Join-Path $c 'bin\java.exe'))) { return $c }
  }
  return ''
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

function Find-AndroidSdk {
  $cands = New-Object 'System.Collections.Generic.List[string]'
  if ($script:cfgAndroidSdk) { $cands.Add((Resolve-Dir $script:cfgAndroidSdk $PSScriptRoot)) }
  foreach ($e in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT)) { if ($e) { $cands.Add($e) } }
  if ($env:LOCALAPPDATA) { $cands.Add((Join-Path $env:LOCALAPPDATA 'Android\Sdk')) }
  if ($env:USERPROFILE)  { $cands.Add((Join-Path $env:USERPROFILE 'AppData\Local\Android\Sdk')) }
  foreach ($d in @('C:\Android\Sdk', 'D:\Android\Sdk', 'E:\Android\Sdk')) { $cands.Add($d) }
  foreach ($c in $cands) {
    if ($c -and (Test-Path -LiteralPath (Join-Path $c 'platforms'))) { return $c }
  }
  return ''
}

Write-Host ''
Write-Host '[检查] 构建环境' -ForegroundColor Cyan

$JavaHome = Find-JavaHome
$JavaMajor = 0
if (-not $JavaHome) {
  Report-Problem "未找到 JDK。请安装 JDK $MinJava（或 Android Studio 自带 JBR），并在配置里填 javaHome"
} else {
  $JavaExe = Join-Path $JavaHome 'bin\java.exe'
  $JavaMajor = Get-JavaMajor $JavaExe
  if ($JavaMajor -gt 0 -and $JavaMajor -lt $MinJava) {
    $msg = "JDK 版本过低：$JavaHome（Java $JavaMajor），需要 >= $MinJava"
    if ($AllowLowerJava) { Warn "$msg；allowLowerJava=true，继续尝试构建" }
    else { Report-Problem "$msg。请换 JDK $MinJava，或配置 javaHome / 把 allowLowerJava 设为 true 尝试" }
  } elseif ($JavaMajor -eq 0) {
    Report-Problem "无法识别 Java 版本：$JavaExe"
  }
  Info "JDK        : $JavaHome (Java $JavaMajor)"
}

$AndroidSdk = Find-AndroidSdk
if (-not $AndroidSdk) {
  Report-Problem '未找到 Android SDK。请安装 Android Studio/SDK，并在配置里填 androidSdk（含 platforms 目录）'
} else {
  Info "Android SDK: $AndroidSdk"
  if ($CompileSdk) {
    $p1 = Join-Path $AndroidSdk "platforms\android-$CompileSdk"
    $p2 = Join-Path $AndroidSdk "platforms\android-$CompileSdk.0"
    if (-not (Test-Path -LiteralPath $p1) -and -not (Test-Path -LiteralPath $p2)) {
      Warn "SDK 里没有 platforms\android-$CompileSdk（或 android-$CompileSdk.0），首次构建可能自动下载或失败"
    }
  }
  $bt = Join-Path $AndroidSdk 'build-tools'
  if (-not (Test-Path -LiteralPath $bt)) { Warn 'SDK 里没有 build-tools，Gradle 构建可能失败' }
}

$npm = Get-Command npm -ErrorAction SilentlyContinue
if (-not $npm) {
  Report-Problem '未找到 npm。请安装 Node.js（>= 20）并确保 npm 在 PATH 里'
} else {
  Info "npm        : $($npm.Source)"
}

$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) {
  Report-Problem '未找到 node。请安装 Node.js（>= 20）并确保 node 在 PATH 里'
} else {
  Info "node       : $($node.Source)"
}

if (-not (Test-Path -LiteralPath $Gradlew)) {
  Report-Problem "找不到 Gradle wrapper：$Gradlew（Android 工程未生成？先执行 npm run add:android / npm run sync:android）"
} else {
  Info "Gradle     : $Gradlew"
}

if (-not (Test-Path -LiteralPath (Join-Path $AppDir 'node_modules\@capacitor\cli'))) {
  if ($AutoInstall) { Warn 'node_modules 里没有 Capacitor，构建前会执行 npm install' }
  else { Report-Problem 'node_modules 里没有 Capacitor，且 autoInstall=false；请先 npm install' }
}

$sign = $cfg.signing
$signReady = $false
$KeystorePath = ''
$signProblem = ''
if ($sign -and $sign.keystore) {
  $KeystorePath = Resolve-Dir ([string]$sign.keystore) $PSScriptRoot
  $miss = @()
  if (-not (Test-Path -LiteralPath $KeystorePath)) { $miss += "keystore 不存在：$KeystorePath" }
  if (-not $sign.storePassword) { $miss += 'storePassword 为空' }
  if (-not $sign.keyAlias)     { $miss += 'keyAlias 为空' }
  if (-not $sign.keyPassword)  { $miss += 'keyPassword 为空' }
  if ($miss.Count -eq 0) { $signReady = $true } else { $signProblem = ($miss -join '；') }
} else {
  $signProblem = 'signing.keystore 未配置'
}

Info "App 版本   : versionName $VersionName / versionCode $VersionCode"
Info "输出目录   : $OutputDir"
if ($doRelease) {
  if ($signReady) { Info "Release 签名: 已配置（$KeystorePath）" }
  elseif ($sign -and $sign.allowUnsignedRelease) { Warn "Release 签名未配全（$signProblem），将构建未签名包（不能直接安装）" }
  else { Report-Problem "要打 release，但签名未配置完整：$signProblem。请填 signing.keystore / storePassword / keyAlias / keyPassword，或设 allowUnsignedRelease=true 只出未签名包" }
}

if ($CheckOnly) {
  Write-Host ''
  if ($issues.Count -gt 0) {
    Write-Host "[检查未通过] 共 $($issues.Count) 项问题，按上面的提示处理后重试" -ForegroundColor Yellow
    Write-Host '  可运行 03-setup-env检查并安装环境.bat 自动检查/安装依赖' -ForegroundColor Yellow
    exit 1
  }
  Write-Host '==================================================' -ForegroundColor Green
  Write-Host '  环境检查通过' -ForegroundColor Green
  Write-Host '==================================================' -ForegroundColor Green
  exit 0
}

# ---------------- 准备依赖 / 同步 ----------------
if (-not (Test-Path -LiteralPath (Join-Path $AppDir 'node_modules\@capacitor\cli'))) {
  Write-Host ''
  Write-Host '[准备] npm install...' -ForegroundColor Cyan
  Push-Location $AppDir
  try { & npm install; $rc = $LASTEXITCODE } finally { Pop-Location }
  if ($rc -ne 0) { Fail "npm install 失败（退出码 $rc）" }
  Ok '依赖安装完成'
}

if ($doSync) {
  Write-Host ''
  Write-Host '[同步] npm run sync:android...' -ForegroundColor Cyan
  if ($ServerUrl) { Info "CAP_SERVER_URL = $ServerUrl（只影响本次同步，不改 capacitor.config.js）" }
  else { Info 'serverUrl 为空，沿用 capacitor.config.js 里的地址' }
  $savedUrl = $env:CAP_SERVER_URL
  if ($ServerUrl) { $env:CAP_SERVER_URL = $ServerUrl }
  Push-Location $AppDir
  try { & npm run sync:android; $rc = $LASTEXITCODE } finally {
    Pop-Location
    $env:CAP_SERVER_URL = $savedUrl
  }
  if ($rc -ne 0) { Fail "npm run sync:android 失败（退出码 $rc）" }
  Ok 'Capacitor 同步完成'
} else {
  Warn '已跳过 Capacitor 同步（--no-sync / syncBeforeBuild=false）'
}

# ---------------- 构建参数 ----------------
$env:JAVA_HOME = $JavaHome
if ($AndroidSdk) {
  $env:ANDROID_HOME = $AndroidSdk
  $env:ANDROID_SDK_ROOT = $AndroidSdk
}

$signExtras = @()
if ($doRelease -and $signReady) {
  $signExtras = @(
    "-Pandroid.injected.signing.store.file=$KeystorePath",
    "-Pandroid.injected.signing.store.password=$([string]$sign.storePassword)",
    "-Pandroid.injected.signing.key.alias=$([string]$sign.keyAlias)",
    "-Pandroid.injected.signing.key.password=$([string]$sign.keyPassword)"
  )
  Warn 'Release 签名密码通过 Gradle 命令行参数传递（仅本机进程可见），不会写入项目文件'
}

function Invoke-Gradle([string[]]$ga) {
  Push-Location $script:AndroidDir
  try { & $script:Gradlew @ga } finally { Pop-Location }
}

function Find-Apk([string]$variant, [datetime]$since) {
  $dir = Join-Path $script:AndroidDir "app\build\outputs\apk\$variant"
  if (-not (Test-Path -LiteralPath $dir)) { return $null }
  $all = @(Get-ChildItem -LiteralPath $dir -Filter '*.apk' -File -ErrorAction SilentlyContinue)
  if ($all.Count -eq 0) { return $null }
  $fresh = @($all | Where-Object { $_.LastWriteTime -ge $since.AddMinutes(-2) })
  if ($fresh.Count -gt 0) { $pool = $fresh } else { $pool = $all }
  $signed = @($pool | Where-Object { $_.Name -notmatch 'unsigned' } | Sort-Object LastWriteTime -Descending)
  if ($signed.Count -gt 0) { return $signed[0] }
  return ($pool | Sort-Object LastWriteTime -Descending)[0]
}

if ($DoClean) {
  Write-Host ''
  Write-Host '[清理] gradlew clean...' -ForegroundColor Cyan
  $null = Invoke-Gradle @('clean', '--console=plain')
  $rc = $LASTEXITCODE
  if ($rc -ne 0) { Fail "gradlew clean 失败（退出码 $rc）" }
  Ok '清理完成'
}

if (-not (Test-Path -LiteralPath $OutputDir)) {
  New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
}

# ---------------- 构建 ----------------
$variants = @()
if ($doDebug)   { $variants += 'debug' }
if ($doRelease) { $variants += 'release' }

$Stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
$results = @()

foreach ($variant in $variants) {
  $task = if ($variant -eq 'debug') { 'assembleDebug' } else { 'assembleRelease' }
  Write-Host ''
  Write-Host "[构建] $task（首次构建可能下载 Gradle/依赖，耗时较长）..." -ForegroundColor Cyan
  $start = Get-Date
  $extra = @()
  if ($variant -eq 'release') { $extra = $signExtras }
  $ga = @($task, '--console=plain') + $extra
  $null = Invoke-Gradle $ga
  $rc = $LASTEXITCODE
  if ($rc -ne 0) {
    Fail "$task 失败（退出码 $rc）。请查看上面的 Gradle 输出；依赖/网络问题可重试，环境问题看 --check"
  }

  $apk = Find-Apk $variant $start
  if (-not $apk) {
    Fail "构建成功但没找到 APK：$AndroidDir\app\build\outputs\apk\$variant"
  }

  $name = $NamePattern
  $name = $name.Replace('{versionName}', $VersionName)
  $name = $name.Replace('{versionCode}', $VersionCode)
  $name = $name.Replace('{variant}', $variant)
  $name = $name.Replace('{stamp}', $Stamp)
  foreach ($ch in [IO.Path]::GetInvalidFileNameChars()) { $name = $name.Replace([string]$ch, '-') }
  if ($name -notmatch '\.apk$') { $name += '.apk' }

  $finalPath = Get-NonClobberName $OutputDir $name
  Copy-Item -LiteralPath $apk.FullName -Destination $finalPath -Force
  $sizeMb = [math]::Round((Get-Item -LiteralPath $finalPath).Length / 1MB, 2)

  $shaPath = ''
  if ($WriteSha) {
    $hash = (Get-FileHash -LiteralPath $finalPath -Algorithm SHA256).Hash.ToUpper()
    $leaf = Split-Path -Leaf $finalPath
    $shaPath = "$finalPath.sha256"
    [IO.File]::WriteAllText($shaPath, ("{0}  {1}`n" -f $hash, $leaf), (New-Object Text.UTF8Encoding $false))
  }

  $results += [pscustomobject]@{
    Variant = $variant
    Path    = $finalPath
    SizeMb  = $sizeMb
    Sha256  = $shaPath
  }
  Ok "$variant APK: $finalPath（$sizeMb MB）"
}

# ---------------- 汇总 ----------------
Write-Host ''
Write-Host '==================================================' -ForegroundColor Green
Write-Host '  打包完成' -ForegroundColor Green
Write-Host '==================================================' -ForegroundColor Green
foreach ($r in $results) {
  Info "$($r.Variant.PadRight(7)): $($r.Path)（$($r.SizeMb) MB）"
  if ($r.Sha256) { Info "SHA256 : $($r.Sha256)" }
}
$adb = ''
if ($AndroidSdk) {
  $adbExe = Join-Path $AndroidSdk 'platform-tools\adb.exe'
  if (Test-Path -LiteralPath $adbExe) { $adb = $adbExe }
}
if ($adb) {
  $first = $results[0].Path
  Info "安装到已连接手机：`"$adb`" install -r `"$first`""
}
