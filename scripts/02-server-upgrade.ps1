# 02-server-upgrade.ps1 - 由 02-server-upgrade服务器升级.bat 调用，负责上传并远程执行升级脚本
# 本文件为 UTF-8 带 BOM，勿用无 BOM 保存（否则中文在 Windows 里会乱码）
#
# 做的事：
#   1. 读取 02-server-upgrade.config.json（服务器 IP / 用户 / 端口 / 密码或密钥）
#   2. 把 02-server-upgrade.sh 传到服务器 /usr/qgTest/qgTest-upgrade.sh
#   3. 以交互方式运行它（服务器上会出现升级菜单）
#
# 认证方式（按优先级）：
#   - 配置里有 password   → 用 PuTTY 的 pscp/plink，密码从配置文件读，用 -pwfile 传递（不出现在命令行）
#   - 配置里有 keyFile    → 用 Windows OpenSSH 的 scp/ssh 走密钥
#   - 都没有             → 用 Windows OpenSSH，运行时手动输入密码
#
# 可选参数（原样传给服务器脚本）：
#   02-server-upgrade服务器升级.bat --status
#   02-server-upgrade服务器升级.bat --sql-only
#   02-server-upgrade服务器升级.bat --code-only
#   02-server-upgrade服务器升级.bat --auto

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8; $OutputEncoding = [Text.Encoding]::UTF8 } catch {}

function Info($m) { Write-Host "      $m" }
function Ok($m)   { Write-Host "      [OK] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "      [提示] $m" -ForegroundColor Yellow }
function Fail($m) { Write-Host ''; Write-Host "[错误] $m" -ForegroundColor Red; exit 1 }

function Resolve-Exe([string]$Name, [string]$Explicit, [string[]]$Candidates) {
  if ($Explicit -and (Test-Path -LiteralPath $Explicit)) { return $Explicit }
  $c = Get-Command $Name -ErrorAction SilentlyContinue
  if ($c -and $c.Source) { return $c.Source }
  foreach ($p in $Candidates) { if ($p -and (Test-Path -LiteralPath $p)) { return $p } }
  return $null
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
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot '02-server-upgrade.config.json' }

Write-Host '==================================================' -ForegroundColor DarkGray
Write-Host '  澳门看板 · 服务器一键升级' -ForegroundColor White
Write-Host '==================================================' -ForegroundColor DarkGray

# ---------------- 读取配置 ----------------
if (-not (Test-Path -LiteralPath $ConfigPath)) { Fail "找不到配置文件: $ConfigPath" }
try {
  $cfg = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
} catch {
  Fail "配置文件不是合法 JSON: $ConfigPath`n       $($_.Exception.Message)"
}

$HostName = [string]$cfg.host
$User     = if ($cfg.user)     { [string]$cfg.user }     else { 'root' }
$Port     = if ($cfg.port)     { [int]$cfg.port }        else { 22 }
$KeyFile  = [string]$cfg.keyFile
$Password = [string]$cfg.password
$HostKey  = [string]$cfg.hostKey
$LocalSh  = if ($cfg.localScript)  { [string]$cfg.localScript }  else { '02-server-upgrade.sh' }
$RemoteSh = if ($cfg.remoteScript) { [string]$cfg.remoteScript } else { '/usr/qgTest/qgTest-upgrade.sh' }

# ---------------- 服务器目录 / 运行参数：从配置传给服务器脚本（QG_* 环境变量） ----------------
# 空值或没写就用服务器脚本里的默认值，方便换服务器时只改配置文件。
$pathMap = [ordered]@{
  'base'      = 'QG_BASE'
  'project'   = 'QG_PROJECT'
  'backup'    = 'QG_BACKUP'
  'sqlDir'    = 'QG_SQL_DIR'
  'sqlDone'   = 'QG_SQL_DONE'
  'packDir'   = 'QG_PACK_DIR'
  'packDone'  = 'QG_PACK_DONE'
  'mysqlHome' = 'QG_MYSQL_HOME'
}
$runtimeMap = [ordered]@{
  'pm2Name'    = 'QG_PM2_NAME'
  'appPort'    = 'QG_PORT'
  'appUser'    = 'QG_APP_USER'
  'heapMb'     = 'QG_HEAP'
  'swapSize'   = 'QG_SWAP_SIZE'
  'verifyUser' = 'QG_VERIFY_USER'
  'verifyPass' = 'QG_VERIFY_PASS'
  'sqlSkip'    = 'QG_SQL_SKIP_PATTERN'
  'keepNextCache' = 'QG_KEEP_NEXT_CACHE'
  'autoSwap'      = 'QG_AUTO_SWAP'
  'autoRetryOnOom' = 'QG_AUTO_RETRY'
  'stopMysqlDuringBuild' = 'QG_STOP_MYSQL'
}

function ShellQuote([string]$s) { return "'" + ($s -replace "'", "'\''") + "'" }
$envPairs = @()
function Add-EnvPairs($obj, $map) {
  if ($null -eq $obj) { return }
  foreach ($k in $map.Keys) {
    $v = $obj.$k
    if ($null -ne $v -and [string]$v -ne '') {
      $script:envPairs += ("{0}={1}" -f $map[$k], (ShellQuote ([string]$v)))
    }
  }
}
Add-EnvPairs $cfg.paths   $pathMap
Add-EnvPairs $cfg.runtime $runtimeMap

# --lowmem：低内存模式（构建 heap 降到 800，并在构建期间暂停 MySQL）
$lowMem = @($passArgs | Where-Object { $_ -eq '--lowmem' }).Count -gt 0
if ($lowMem) {
  $passArgs = @($passArgs | Where-Object { $_ -ne '--lowmem' })
  $envPairs = @($envPairs | Where-Object { $_ -notmatch '^QG_HEAP=' -and $_ -notmatch '^QG_STOP_MYSQL=' })
  $envPairs += "QG_HEAP=800"
  $envPairs += "QG_STOP_MYSQL=1"
  Info '低内存模式：构建 heap=800，构建期间暂停 MySQL'
}

# 配置里有明文密码时，尽量把配置文件权限收紧到当前用户（失败不影响运行）
$pwInConfig = $false
if ($Password) {
  $pwInConfig = $true
  try {
    & icacls $ConfigPath /inheritance:r /grant:r "$($env:USERNAME):(R,W)" *> $null
  } catch {}
}

# 私钥：相对路径按本脚本所在目录解析（方便整个目录拷到其它电脑）；
# 并复制到临时文件后收紧权限——E:/F: 等无 ACL 的盘、或权限过宽时 ssh 会拒绝加载私钥。
$KeyTmp = ''
if ($KeyFile) {
  if (-not [IO.Path]::IsPathRooted($KeyFile)) { $KeyFile = Join-Path $PSScriptRoot $KeyFile }
  $KeySource = $KeyFile
  if (-not (Test-Path -LiteralPath $KeyFile)) { Fail "找不到私钥文件：$KeyFile" }
  try {
    $KeyTmp = Join-Path ([IO.Path]::GetTempPath()) ("qgtest-key-{0}" -f $PID)
    Copy-Item -LiteralPath $KeyFile -Destination $KeyTmp -Force
    & icacls $KeyTmp /inheritance:r /grant:r "$($env:USERNAME):(R)" *> $null
    $KeyFile = $KeyTmp
  } catch {
    $KeyTmp = ''
    Warn "私钥临时副本创建失败，直接使用原文件：$($_.Exception.Message)"
  }
}

if (-not $HostName -or $HostName -match '^(YOUR_|请填写|服务器)') {
  Write-Host ''
  Warn '还没有配置服务器 IP'
  Write-Host '  请输入服务器公网 IP（例如 47.100.1.23）：' -NoNewline -ForegroundColor Cyan
  $HostName = (Read-Host).Trim()
  if (-not $HostName) { Fail '未输入服务器 IP，退出' }
  # 回写配置，下次不再问
  try {
    $cfg | Add-Member -NotePropertyName host -NotePropertyValue $HostName -Force
    [IO.File]::WriteAllText($ConfigPath, ($cfg | ConvertTo-Json -Depth 6),
        (New-Object Text.UTF8Encoding $true))
    Ok "已写入配置: $ConfigPath"
  } catch { Warn "配置回写失败（不影响本次升级）：$($_.Exception.Message)" }
}

# 本机脚本路径（相对路径按 ps1 所在目录解析）
if (-not [IO.Path]::IsPathRooted($LocalSh)) { $LocalSh = Join-Path $PSScriptRoot $LocalSh }
if (-not (Test-Path -LiteralPath $LocalSh)) { Fail "找不到本地升级脚本: $LocalSh" }

# ---------------- 上传（统一转 LF，并用 ASCII 临时文件名，避开中文路径/换行的兼容问题） ----------------
$uploadPath = $LocalSh
$tempFile = ''
$pwFile = ''
try {
  $text = [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($LocalSh))
  $changed = $false
  if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1); $changed = $true }
  if ($text -match "`r`n") { $text = $text -replace "`r`n", "`n"; $changed = $true }
  $tempFile = Join-Path ([IO.Path]::GetTempPath()) ("qgtest-upgrade-{0}.sh" -f $PID)
  [IO.File]::WriteAllText($tempFile, $text, (New-Object Text.UTF8Encoding $false))
  $uploadPath = $tempFile
  if ($changed) { Warn '本地脚本含 CRLF/BOM，已转成 LF 后上传' }
} catch { $tempFile = ''; Warn "脚本预处理失败，直接上传原文件：$($_.Exception.Message)" }

$target = "$User@$HostName"
Write-Host ''
Info "服务器   : $target"
Info "远程路径 : $RemoteSh"
Info "本地脚本 : $LocalSh"

$remoteCmd = "chmod +x '$RemoteSh' && "
if ($envPairs.Count -gt 0) { $remoteCmd += 'env ' + ($envPairs -join ' ') + ' ' }
$remoteCmd += "bash '$RemoteSh'"
if ($passArgs.Count -gt 0) { $remoteCmd += ' ' + ($passArgs -join ' ') }
if ($cfg.paths -and $cfg.paths.project) {
  Info "服务器目录: 项目 $($cfg.paths.project) / 包 $($cfg.paths.packDir) → 归档 $($cfg.paths.packDone)"
}

$rc = 1
try {
  # ---------------- 选认证方式 ----------------
  $usePutty = [bool]$Password
  $PlinkExe = $null; $PscpExe = $null
  if ($usePutty) {
    $PlinkExe = Resolve-Exe 'plink' ([string]$cfg.plinkPath) @(
      "$env:ProgramFiles\PuTTY\plink.exe", "${env:ProgramFiles(x86)}\PuTTY\plink.exe")
    $PscpExe = Resolve-Exe 'pscp' ([string]$cfg.pscpPath) @(
      "$env:ProgramFiles\PuTTY\pscp.exe", "${env:ProgramFiles(x86)}\PuTTY\pscp.exe")
    if (-not $PlinkExe -or -not $PscpExe) {
      Warn '配置了 password，但没找到 PuTTY 的 plink/pscp；改为手动输入密码'
      $usePutty = $false
    }
  }

  if ($usePutty) {
    $authText = "密码（配置文件，PuTTY）"
    Info "认证方式 : $authText"
    if ($pwInConfig) { Warn '配置文件含明文密码，已尽量把文件权限限制为当前用户；请勿提交/分享该文件' }

    # 密码写入临时文件，用 -pwfile 传给 plink/pscp（不出现在命令行里）
    $pwFile = Join-Path ([IO.Path]::GetTempPath()) ("qgtest-pw-{0}.txt" -f $PID)
    [IO.File]::WriteAllText($pwFile, $Password, (New-Object Text.UTF8Encoding $false))
    try { & icacls $pwFile /inheritance:r /grant:r "$($env:USERNAME):(R,W)" *> $null } catch {}

    $common = @()
    if ($HostKey) { $common += @('-batch', '-hostkey', $HostKey) }
    if ($KeyFile) { $common += @('-i', $KeyFile) }
    $common += @('-pwfile', $pwFile)
    if ($Port -ne 22) { $common += @('-P', "$Port") }

    Write-Host ''
    Write-Host '[1/2] 上传升级脚本...' -ForegroundColor Cyan
    & $PscpExe @common $uploadPath "${target}:$RemoteSh"
    if ($LASTEXITCODE -ne 0) { Fail "上传失败（pscp 退出码 $LASTEXITCODE）。请确认：服务器 IP/端口/账号密码正确；/usr/qgTest 目录可写" }
    Ok '上传完成'

    Write-Host ''
    Write-Host '[2/2] 在服务器上运行升级脚本...' -ForegroundColor Cyan
    & $PlinkExe @common '-t' $target $remoteCmd
    $rc = $LASTEXITCODE
  }
  else {
    if (-not (Get-Command ssh -ErrorAction SilentlyContinue)) {
      Fail 'Windows 上没有找到 ssh 客户端。请用「设置 → 应用 → 可选功能 → OpenSSH 客户端」安装后重试'
    }
    if (-not (Get-Command scp -ErrorAction SilentlyContinue)) {
      Fail 'Windows 上没有找到 scp 客户端（同上，安装 OpenSSH 客户端）'
    }
    if ($KeyFile) { Info "认证方式 : 密钥（$KeySource）" } else { Info '认证方式 : 运行时手动输入密码' }

    $sshCommon = @('-o', 'ConnectTimeout=15', '-o', 'ServerAliveInterval=30')
    if ($KeyFile) { $sshCommon += @('-i', $KeyFile) }

    Write-Host ''
    Write-Host '[1/2] 上传升级脚本...' -ForegroundColor Cyan
    $scpArgs = @() + $sshCommon
    if ($Port -ne 22) { $scpArgs += @('-P', "$Port") }
    $scpArgs += @($uploadPath, "${target}:$RemoteSh")
    & scp @scpArgs
    if ($LASTEXITCODE -ne 0) { Fail "上传失败（scp 退出码 $LASTEXITCODE）。请确认：服务器 IP/端口/账号可登录；/usr/qgTest 目录存在且可写" }
    Ok '上传完成'

    Write-Host ''
    Write-Host '[2/2] 在服务器上运行升级脚本...' -ForegroundColor Cyan
    $sshArgs = @('-t') + $sshCommon
    if ($Port -ne 22) { $sshArgs += @('-p', "$Port") }
    $sshArgs += @($target, $remoteCmd)
    & ssh @sshArgs
    $rc = $LASTEXITCODE
  }
}
finally {
  if ($tempFile -and (Test-Path -LiteralPath $tempFile)) { Remove-Item -LiteralPath $tempFile -Force -ErrorAction SilentlyContinue }
  if ($pwFile -and (Test-Path -LiteralPath $pwFile)) { Remove-Item -LiteralPath $pwFile -Force -ErrorAction SilentlyContinue }
  if ($KeyTmp -and (Test-Path -LiteralPath $KeyTmp)) { Remove-Item -LiteralPath $KeyTmp -Force -ErrorAction SilentlyContinue }
}

Write-Host ''
if ($rc -eq 0) {
  Write-Host '==================================================' -ForegroundColor Green
  Write-Host '  远程执行结束（退出码 0）' -ForegroundColor Green
  Write-Host '==================================================' -ForegroundColor Green
} else {
  Write-Host "  远程执行结束（退出码 $rc），请查看上面的输出" -ForegroundColor Yellow
}
exit $rc
