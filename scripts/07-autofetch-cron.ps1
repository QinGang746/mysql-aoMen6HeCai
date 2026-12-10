# 07-autofetch-cron.ps1 - 由 07-autofetch-cron自动采集定时.bat 调用
# 本文件为 UTF-8 带 BOM，勿用无 BOM 保存（否则中文在 Windows 里会乱码）
#
# 做的事：
#   1. 读取 07-autofetch-cron.config.json（服务器 / 项目目录 / 时间点）
#   2. 把 07-autofetch-cron.sh 传到服务器并执行
#   3. 服务器脚本会：生成/复用 cron 密钥 → 按需重启 pm2 → 更新数据库开关和时间点 → 写 crontab
#
# 认证方式（与 02-server-upgrade 一致，按优先级）：
#   - 配置里有 password   → 用 PuTTY 的 pscp/plink，密码用 -pwfile 传递（不出现在命令行）
#   - 配置里有 keyFile    → 用 Windows OpenSSH 的 scp/ssh 走密钥
#   - 都没有             → 用 Windows OpenSSH，运行时手动输入密码
#
# 可选参数（原样传给服务器脚本）：
#   07-autofetch-cron自动采集定时.bat              配置定时（会询问一次）
#   07-autofetch-cron自动采集定时.bat --yes        不询问，直接执行
#   07-autofetch-cron自动采集定时.bat --show       只查看当前配置
#   07-autofetch-cron自动采集定时.bat --disable    关闭定时
#   07-autofetch-cron自动采集定时.bat --test       配置后立即触发一次采集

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
$autoYes = $false
$i = 0
while ($i -lt $args.Count) {
  $a = [string]$args[$i]
  if ($a -eq '-ConfigPath' -and ($i + 1) -lt $args.Count) {
    $ConfigPath = [string]$args[$i + 1]; $i += 2; continue
  }
  if ($a -eq '--yes' -or $a -eq '-y') { $autoYes = $true; $i++; continue }
  $passArgs += $a
  $i++
}
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot '07-autofetch-cron.config.json' }

Write-Host '==================================================' -ForegroundColor DarkGray
Write-Host '  澳门看板 · 自动采集定时配置' -ForegroundColor White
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
$LocalSh  = if ($cfg.localScript)  { [string]$cfg.localScript }  else { '07-autofetch-cron.sh' }
$RemoteSh = if ($cfg.remoteScript) { [string]$cfg.remoteScript } else { '/usr/qgTest/qgTest-autofetch-cron.sh' }

$ProjectDir = if ($cfg.paths.project)    { [string]$cfg.paths.project }    else { '/usr/qgTest/2.1.0-aoMenProduct' }
$MysqlHome  = if ($cfg.paths.mysqlHome)  { [string]$cfg.paths.mysqlHome }  else { '/usr/qgTest/1.1.0-Mysql8.4.13' }
$Pm2Name    = if ($cfg.runtime.pm2Name)  { [string]$cfg.runtime.pm2Name }  else { 'aomen' }
$AppPort    = if ($cfg.runtime.appPort)  { [string]$cfg.runtime.appPort }  else { '3000' }
$RestartPm2 = if ($cfg.runtime.restartPm2 -eq $false) { '0' } else { '1' }
$Times      = if ($cfg.autofetch.times)  { [string]$cfg.autofetch.times }  else { '09:30,12:30,15:30,17:30,19:30,20:30' }
$Enabled    = if ($cfg.autofetch.enabled -eq $false) { '0' } else { '1' }
$LogFile    = if ($cfg.autofetch.logFile) { [string]$cfg.autofetch.logFile } else { '/var/log/autofetch-cron.log' }

if ($Times -notmatch '^([01][0-9]|2[0-3]):[0-5][0-9](,([01][0-9]|2[0-3]):[0-5][0-9])*$') {
  Fail "配置里的 autofetch.times 格式不对：$Times`n       应为 HH:MM,HH:MM,...，例如 09:30,12:30,15:30,17:30,19:30,20:30"
}

# ---------------- 交互菜单（双击且未带参数时） ----------------
if ($passArgs.Count -eq 0) {
  Write-Host ''
  Write-Host '  请选择要执行的操作：' -ForegroundColor Cyan
  Write-Host '    1. 查看定时配置（数据库开关 / 时间点 / 密钥 / crontab）'
  Write-Host '    2. 查询今日采集任务（按触发类型 / 状态）'
  Write-Host '    3. 查询挂起区（未落库数量）'
  Write-Host '    4. 查询平台采集状态（今日已采 / 未采）'
  Write-Host '    5. 查询最近采集任务明细'
  Write-Host '    6. 查询今日预测落库统计'
  Write-Host '    7. 查看 cron 日志（最近 50 行）'
  Write-Host '    8. 配置 / 更新定时（写数据库 + crontab，会重启 pm2）'
  Write-Host '    9. 立即触发一次采集（耗时几分钟）'
  Write-Host '   10. 关闭定时'
  Write-Host '    0. 退出'
  Write-Host ''
  Write-Host '  请输入编号：' -NoNewline -ForegroundColor Cyan
  $sel = (Read-Host).Trim()
  switch ($sel) {
    '1'  { $passArgs = @('--query', 'config') }
    '2'  { $passArgs = @('--query', 'tasks') }
    '3'  { $passArgs = @('--query', 'pending') }
    '4'  { $passArgs = @('--query', 'platforms') }
    '5'  { $passArgs = @('--query', 'recent') }
    '6'  { $passArgs = @('--query', 'today') }
    '7'  { $passArgs = @('--query', 'log') }
    '8'  { $passArgs = @() }
    '9'  { $passArgs = @('--test') }
    '10' { $passArgs = @('--disable') }
    '0'  { Write-Host ''; Info '已退出'; exit 0 }
    default { Fail '无效的编号，请重新运行脚本' }
  }
}

$isQuery   = @($passArgs | Where-Object { $_ -eq '--query' -or $_ -eq '--show' }).Count -gt 0
$isDisable = @($passArgs | Where-Object { $_ -eq '--disable' }).Count -gt 0
$isTest    = @($passArgs | Where-Object { $_ -eq '--test' }).Count -gt 0
$queryCat  = ''
if ($isQuery) {
  $qi = [array]::IndexOf([string[]]$passArgs, '--query')
  if ($qi -ge 0 -and ($qi + 1) -lt $passArgs.Count) { $queryCat = [string]$passArgs[$qi + 1] }
  if (-not $queryCat) { $queryCat = 'config' }
}

# ---------------- 服务器环境变量（传给 shell 脚本） ----------------
function ShellQuote([string]$s) { return "'" + ($s -replace "'", "'\''") + "'" }
$envPairs = @()
function Add-Env([string]$k, [string]$v) {
  if ($null -ne $v -and [string]$v -ne '') { $script:envPairs += ("{0}={1}" -f $k, (ShellQuote ([string]$v))) }
}
Add-Env 'QG_PROJECT'    $ProjectDir
Add-Env 'QG_PM2_NAME'   $Pm2Name
Add-Env 'QG_PORT'       $AppPort
Add-Env 'QG_MYSQL_HOME' $MysqlHome
Add-Env 'QG_TIMES'      $Times
Add-Env 'QG_ENABLED'    $Enabled
Add-Env 'QG_LOG'        $LogFile
Add-Env 'QG_RESTART'    $RestartPm2

# 配置里有明文密码时，尽量把配置文件权限收紧到当前用户（失败不影响运行）
$pwInConfig = $false
if ($Password) {
  $pwInConfig = $true
  try { & icacls $ConfigPath /inheritance:r /grant:r "$($env:USERNAME):(R,W)" *> $null } catch {}
}

# 私钥：相对路径按本脚本所在目录解析；复制到临时文件并收紧权限
$KeyTmp = ''
$KeySource = ''
if ($KeyFile) {
  if (-not [IO.Path]::IsPathRooted($KeyFile)) { $KeyFile = Join-Path $PSScriptRoot $KeyFile }
  if (-not (Test-Path -LiteralPath $KeyFile)) { Fail "找不到私钥文件：$KeyFile" }
  $KeySource = $KeyFile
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
  try {
    $cfg | Add-Member -NotePropertyName host -NotePropertyValue $HostName -Force
    [IO.File]::WriteAllText($ConfigPath, ($cfg | ConvertTo-Json -Depth 8), (New-Object Text.UTF8Encoding $true))
    Ok "已写入配置: $ConfigPath"
  } catch { Warn "配置回写失败（不影响本次执行）：$($_.Exception.Message)" }
}

# 本机脚本路径（相对路径按 ps1 所在目录解析）
if (-not [IO.Path]::IsPathRooted($LocalSh)) { $LocalSh = Join-Path $PSScriptRoot $LocalSh }
if (-not (Test-Path -LiteralPath $LocalSh)) { Fail "找不到本地服务器脚本: $LocalSh" }

# ---------------- 执行计划确认 ----------------
Write-Host ''
Info "服务器   : $User@$HostName`:$Port"
Info "项目目录 : $ProjectDir"
Info "时间点   : $Times"
Info "总开关   : $(if ($Enabled -eq '1') { '开启' } else { '关闭' })"
Info "重启 pm2 : $(if ($RestartPm2 -eq '1') { "是（$Pm2Name，约中断 1-2 秒）" } else { '否' })"
Info "cron 日志: $LogFile"

if ($isQuery) {
  Info "模式     : 查询（$queryCat），只读不改动"
} elseif ($isDisable) {
  Info '模式     : 关闭定时（总开关=0 + 删除 crontab）'
} elseif ($isTest) {
  Info '模式     : 配置后立即触发一次采集'
} else {
  Info '模式     : 配置定时'
}

if (-not $autoYes -and -not $isQuery) {
  Write-Host ''
  Write-Host '  确认继续？(y/N) ' -NoNewline -ForegroundColor Cyan
  $ans = (Read-Host).Trim().ToLower()
  if ($ans -ne 'y' -and $ans -ne 'yes') { Write-Host ''; Warn '已取消'; exit 0 }
}

# ---------------- 上传（统一转 LF，并用 ASCII 临时文件名，避开中文路径/换行问题） ----------------
$uploadPath = $LocalSh
$tempFile = ''
$pwFile = ''
try {
  $text = [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($LocalSh))
  $changed = $false
  if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1); $changed = $true }
  if ($text -match "`r`n") { $text = $text -replace "`r`n", "`n"; $changed = $true }
  $tempFile = Join-Path ([IO.Path]::GetTempPath()) ("qgtest-autofetch-{0}.sh" -f $PID)
  [IO.File]::WriteAllText($tempFile, $text, (New-Object Text.UTF8Encoding $false))
  $uploadPath = $tempFile
  if ($changed) { Warn '本地脚本含 CRLF/BOM，已转成 LF 后上传' }
} catch { $tempFile = ''; Warn "脚本预处理失败，直接上传原文件：$($_.Exception.Message)" }

$target = "$User@$HostName"
$remoteCmd = "chmod +x '$RemoteSh' && env " + ($envPairs -join ' ') + " bash '$RemoteSh'"
if ($passArgs.Count -gt 0) { $remoteCmd += ' ' + ($passArgs -join ' ') }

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
    Info '认证方式 : 密码（配置文件，PuTTY）'
    if ($pwInConfig) { Warn '配置文件含明文密码，已尽量把文件权限限制为当前用户；请勿提交/分享该文件' }

    $pwFile = Join-Path ([IO.Path]::GetTempPath()) ("qgtest-pw-{0}.txt" -f $PID)
    [IO.File]::WriteAllText($pwFile, $Password, (New-Object Text.UTF8Encoding $false))
    try { & icacls $pwFile /inheritance:r /grant:r "$($env:USERNAME):(R,W)" *> $null } catch {}

    $common = @()
    if ($HostKey) { $common += @('-batch', '-hostkey', $HostKey) }
    if ($KeyFile) { $common += @('-i', $KeyFile) }
    $common += @('-pwfile', $pwFile)
    if ($Port -ne 22) { $common += @('-P', "$Port") }

    Write-Host ''
    Write-Host '[1/2] 上传配置脚本...' -ForegroundColor Cyan
    & $PscpExe @common $uploadPath "${target}:$RemoteSh"
    if ($LASTEXITCODE -ne 0) { Fail "上传失败（pscp 退出码 $LASTEXITCODE）。请确认：服务器 IP/端口/账号密码正确；/usr/qgTest 目录可写" }
    Ok '上传完成'

    Write-Host ''
    Write-Host '[2/2] 在服务器上执行配置...' -ForegroundColor Cyan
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
    Write-Host '[1/2] 上传配置脚本...' -ForegroundColor Cyan
    $scpArgs = @() + $sshCommon
    if ($Port -ne 22) { $scpArgs += @('-P', "$Port") }
    $scpArgs += @($uploadPath, "${target}:$RemoteSh")
    & scp @scpArgs
    if ($LASTEXITCODE -ne 0) { Fail "上传失败（scp 退出码 $LASTEXITCODE）。请确认：服务器 IP/端口/账号可登录；/usr/qgTest 目录存在且可写" }
    Ok '上传完成'

    Write-Host ''
    Write-Host '[2/2] 在服务器上执行配置...' -ForegroundColor Cyan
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