# 06-db-backup.ps1 - 由 06-db-backup数据库备份.bat 调用
# 本文件为 UTF-8 带 BOM，勿用无 BOM 保存（否则中文在 Windows 里会乱码）
#
# 做的事：
#   1. 读取 06-db-backup.config.json（SSH 连接 + MySQL 账号 + 本机输出目录）
#   2. 把 06-db-backup.sh 和临时 my.cnf 上传到服务器（my.cnf 权限 600，命令行不出现密码）
#   3. 在服务器上 mysqldump 出 lottery-*.sql，并取回 SHA256 / 大小
#   4. 下载到本机临时目录，校验 SHA256 后再改名落盘（避免中文路径的 scp 兼容问题）
#   5. 默认删除服务器临时 dump（--keep-remote 可保留），失败时保留并打印路径
#
# 认证方式（与 02-server-upgrade 一致，按优先级）：
#   - 配置里有 password   → 用 PuTTY 的 pscp/plink，密码用 -pwfile 传递（不出现在命令行）
#   - 配置里有 keyFile    → 用 Windows OpenSSH 的 scp/ssh 走密钥
#   - 都没有             → 用 Windows OpenSSH，运行时手动输密码
#
# 可选参数：
#   06-db-backup数据库备份.bat --check           只检查服务器/数据库连接，不导出
#   06-db-backup数据库备份.bat --output "D:\x"   临时覆盖输出目录
#   06-db-backup数据库备份.bat --keep-remote     服务器上也保留一份 dump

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

function Quote-Remote([string]$s) { return "'" + ($s -replace "'", "'\''") + "'" }
function Cnf-Escape([string]$s) { return (($s -replace '\\', '\\\\') -replace '"', '\"') }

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
if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot '06-db-backup.config.json' }

$CheckOnly = $false
$KeepRemoteFlag = $false
$OutputOverride = ''
$rest = @()
for ($j = 0; $j -lt $passArgs.Count; $j++) {
  $a = [string]$passArgs[$j]
  if ($a -eq '--check') { $CheckOnly = $true }
  elseif ($a -eq '--keep-remote') { $KeepRemoteFlag = $true }
  elseif ($a -eq '--output') {
    if (($j + 1) -ge $passArgs.Count) { Fail '--output 后面要跟输出目录' }
    $j++; $OutputOverride = [string]$passArgs[$j]
  }
  else { $rest += $a }
}
if ($rest.Count -gt 0) { Fail "未知参数：$($rest -join ' ')（可用 --check / --output <目录> / --keep-remote）" }

Write-Host '==================================================' -ForegroundColor DarkGray
Write-Host '  澳门看板 · 数据库备份下载' -ForegroundColor White
Write-Host '==================================================' -ForegroundColor DarkGray

# ---------------- 读取配置 ----------------
if (-not (Test-Path -LiteralPath $ConfigPath)) { Fail "找不到配置文件: $ConfigPath" }
try {
  $cfg = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
} catch {
  Fail "配置文件不是合法 JSON: $ConfigPath`n       $($_.Exception.Message)"
}

$HostName = [string]$cfg.host
$SshUser  = if ($cfg.user) { [string]$cfg.user } else { 'root' }
$SshPort  = if ($cfg.port) { [int]$cfg.port } else { 22 }
$KeyFile  = [string]$cfg.keyFile
$Password = [string]$cfg.password
$HostKey  = [string]$cfg.hostKey

$db = $cfg.db
if (-not $db) { Fail '配置缺少 db 段（数据库连接参数）' }
$DbHost   = if ($db.host) { [string]$db.host } else { '127.0.0.1' }
$DbPort   = if ($db.port) { [int]$db.port } else { 3306 }
$DbUser   = if ($db.user) { [string]$db.user } else { 'root' }
$DbPass   = [string]$db.password
$DbName   = if ($db.name) { [string]$db.name } else { 'lottery' }
$DbEnvFile = [string]$db.envFile
$MysqlHome = [string]$db.mysqlHome
$DumpOptions = if ($db.dumpOptions) { [string]$db.dumpOptions } else { '--single-transaction --quick --routines --triggers --no-tablespaces' }

$RemoteDir = if ($cfg.remoteDir) { [string]$cfg.remoteDir } else { '/tmp/qgtest-db-backup' }
$RemoteSh  = if ($cfg.remoteScript) { [string]$cfg.remoteScript } else { "$RemoteDir/06-db-backup.sh" }
$NamePattern = if ($cfg.namePattern) { [string]$cfg.namePattern } else { 'lottery-全量备份-{stamp}.sql' }
$KeepRemote = $KeepRemoteFlag -or [bool]$cfg.keepRemote

$OutputDir = if ($OutputOverride) { $OutputOverride }
             elseif ($cfg.outputDir) { [string]$cfg.outputDir }
             else { Fail '配置缺少 outputDir（本机下载目录），也可用 --output 指定' }

if (-not $HostName) { Fail '配置缺少 host（服务器 IP）' }
if ($NamePattern -match '[\\/]') { Fail "namePattern 不能带路径分隔符：$NamePattern" }
if ($RemoteDir -match '[^\x00-\x7F]') { Warn '服务器临时目录含非 ASCII 字符，可能导致上传/下载失败' }

$now = Get-Date
$Stamp = $now.ToString('yyyyMMdd-HHmmss')
$LocalName = $NamePattern.Replace('{stamp}', $Stamp).Replace('{db}', $DbName).Replace('{date}', $now.ToString('yyyyMMdd'))
if ($LocalName -notmatch '\.sql$') { $LocalName += '.sql' }

$Target     = "$SshUser@$HostName"
$RemoteFile = "$RemoteDir/lottery-dump-$Stamp.sql"
$RemoteCred = "$RemoteDir/.my.cnf-$Stamp"
$dbPassPresent = [bool]$DbPass
$keepLocalTmp = $false

Write-Host ''
Info "服务器     : $Target (SSH $SshPort)"
Info "MySQL      : $DbUser@$DbHost`:$DbPort / $DbName"
if ($CheckOnly) { Info '模式       : 只检查连接（--check）' }
else            { Info "输出目录   : $OutputDir" }

# ---------------- 私钥 / 认证准备 ----------------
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

$usePutty = [bool]$Password
$PlinkExe = $null; $PscpExe = $null
$puttyCommon = @()
$sshOpts = @()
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
  Info '认证方式   : 密码（配置文件，PuTTY）'
  $pwFile = Join-Path ([IO.Path]::GetTempPath()) ("qgtest-pw-{0}.txt" -f $PID)
  [IO.File]::WriteAllText($pwFile, $Password, (New-Object Text.UTF8Encoding $false))
  try { & icacls $pwFile /inheritance:r /grant:r "$($env:USERNAME):(R,W)" *> $null } catch {}
  $puttyCommon = @('-batch')
  if ($HostKey) { $puttyCommon += @('-hostkey', $HostKey) }
  if ($KeyFile) { $puttyCommon += @('-i', $KeyFile) }
  $puttyCommon += @('-pwfile', $pwFile)
  if ($SshPort -ne 22) { $puttyCommon += @('-P', "$SshPort") }
} else {
  if (-not (Get-Command ssh -ErrorAction SilentlyContinue)) {
    Fail 'Windows 上没有找到 ssh 客户端。请用「设置 → 应用 → 可选功能 → OpenSSH 客户端」安装后重试'
  }
  if (-not (Get-Command scp -ErrorAction SilentlyContinue)) {
    Fail 'Windows 上没有找到 scp 客户端（同上，安装 OpenSSH 客户端）'
  }
  if ($KeyFile) { Info "认证方式   : 密钥（$KeySource）" } else { Info '认证方式   : 运行时手动输入密码' }
  # 公共选项（不含端口，ssh 用 -p、scp 用 -P，后面分别拼）
  $sshBaseOpts = @('-o', 'ConnectTimeout=15', '-o', 'ServerAliveInterval=30')
  if ($KeyFile) { $sshBaseOpts += @('-i', $KeyFile, '-o', 'BatchMode=yes') }
  $sshOpts = @() + $sshBaseOpts
  if ($SshPort -ne 22) { $sshOpts += @('-p', "$SshPort") }
}

$scpOpts = @()
if ($usePutty) {
  $scpOpts = $puttyCommon
} else {
  $scpOpts = @() + $sshBaseOpts
  if ($SshPort -ne 22) { $scpOpts += @('-P', "$SshPort") }
}

# ---------------- 远程操作封装 ----------------
# 注意：这些函数不 return 退出码，避免把命令输出当成返回值；
# 调用方用 `$null = 函数 ...` 丢弃输出，再从 $LASTEXITCODE 取退出码。
function Invoke-Remote([string]$cmd) {
  if ($script:usePutty) { & $script:PlinkExe @script:puttyCommon $script:Target $cmd }
  else { & ssh @script:sshOpts $script:Target $cmd }
}
function Copy-Up([string]$localPath, [string]$remotePath) {
  if ($script:usePutty) { & $script:pscpExe @script:puttyCommon $localPath "${script:Target}:$remotePath" }
  else { & scp @script:scpOpts $localPath "${script:Target}:$remotePath" }
}
function Copy-Down([string]$remotePath, [string]$localPath) {
  if ($script:usePutty) { & $script:pscpExe @script:puttyCommon "${script:Target}:$remotePath" $localPath }
  else { & scp @script:scpOpts "${script:Target}:$remotePath" $localPath }
}
function Remove-RemoteFiles([string[]]$paths) {
  if (-not $paths -or $paths.Count -eq 0) { return }
  $q = ($paths | ForEach-Object { Quote-Remote $_ }) -join ' '
  $cmd = "rm -f $q 2>/dev/null; rmdir $(Quote-Remote $RemoteDir) 2>/dev/null || true"
  try {
    if ($script:usePutty) { & $script:PlinkExe @script:puttyCommon $script:Target $cmd | Out-Null }
    else { & ssh @script:sshOpts $script:Target $cmd | Out-Null }
  } catch {}
}

# ---------------- 主流程 ----------------
$localSh = Join-Path $PSScriptRoot '06-db-backup.sh'
if (-not (Test-Path -LiteralPath $localSh)) { Fail "找不到备份脚本：$localSh" }

# 本地备份脚本统一转 LF、去 BOM，再用 ASCII 临时名上传
$shTmp = ''
$credLocal = ''
$localDump = ''
$pwFileLocal = if ($usePutty) { $pwFile } else { '' }
$remoteTouched = $false
$downloadOk = $false
$dumpDone = $false
$finalPath = ''

try {
  $text = [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($localSh))
  $changed = $false
  if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1); $changed = $true }
  if ($text -match "`r`n") { $text = $text -replace "`r`n", "`n"; $changed = $true }
  $shTmp = Join-Path ([IO.Path]::GetTempPath()) ("qgtest-dbbackup-{0}.sh" -f $PID)
  [IO.File]::WriteAllText($shTmp, $text, (New-Object Text.UTF8Encoding $false))
  if ($changed) { Warn '本地备份脚本含 CRLF/BOM，已转成 LF 后上传' }

  if ($dbPassPresent) {
    $credLocal = Join-Path ([IO.Path]::GetTempPath()) ("qgtest-my-{0}.cnf" -f $PID)
    $credText = "[client]`nuser=`"$(Cnf-Escape $DbUser)`"`npassword=`"$(Cnf-Escape $DbPass)`"`nhost=`"$(Cnf-Escape $DbHost)`"`nport=`"$DbPort`"`n"
    [IO.File]::WriteAllText($credLocal, $credText, (New-Object Text.UTF8Encoding $false))
    try { & icacls $credLocal /inheritance:r /grant:r "$($env:USERNAME):(R,W)" *> $null } catch {}
  } else {
    Warn "db.password 为空，改由服务器读取 $DbEnvFile 里的 DB_USER/DB_PASSWORD"
  }

  Write-Host ''
  Write-Host '[1/4] 准备服务器目录...' -ForegroundColor Cyan
  $setupCmd = "mkdir -p $(Quote-Remote $RemoteDir) && chmod 700 $(Quote-Remote $RemoteDir)"
  $null = Invoke-Remote $setupCmd
  $rc = $LASTEXITCODE
  if ($rc -ne 0) { Fail "服务器目录创建失败（退出码 $rc）：$RemoteDir（请确认 SSH 可登录且目录可写）" }
  $remoteTouched = $true

  Write-Host ''
  Write-Host '[2/4] 上传备份脚本与临时凭据...' -ForegroundColor Cyan
  $null = Copy-Up $shTmp $RemoteSh
  $rc = $LASTEXITCODE
  if ($rc -ne 0) { Fail "上传备份脚本失败（退出码 $rc）" }
  if ($dbPassPresent) {
    $null = Copy-Up $credLocal $RemoteCred
    $rc = $LASTEXITCODE
    if ($rc -ne 0) { Fail "上传数据库凭据失败（退出码 $rc）" }
    # 上传后再收紧权限（上传前文件还不存在）
    $null = Invoke-Remote "chmod 600 $(Quote-Remote $RemoteCred)"
    $rc = $LASTEXITCODE
    if ($rc -ne 0) { Fail "设置数据库凭据文件权限失败（退出码 $rc）" }
  }
  Ok '上传完成'

  Write-Host ''
  Write-Host '[3/4] 在服务器上执行备份...' -ForegroundColor Cyan
  $envPairs = @(
    "QG_REMOTE_DIR=$(Quote-Remote $RemoteDir)",
    "QG_STAMP=$(Quote-Remote $Stamp)",
    "QG_DB_HOST=$(Quote-Remote $DbHost)",
    "QG_DB_PORT=$(Quote-Remote ([string]$DbPort))",
    "QG_DB_NAME=$(Quote-Remote $DbName)",
    "QG_MYSQL_HOME=$(Quote-Remote $MysqlHome)",
    "QG_DB_ENV_FILE=$(Quote-Remote $DbEnvFile)",
    "QG_DUMP_OPTIONS=$(Quote-Remote $DumpOptions)"
  )
  if ($dbPassPresent) { $envPairs += "QG_CRED_FILE=$(Quote-Remote $RemoteCred)" }
  $runCmd = 'env ' + ($envPairs -join ' ') + " bash $(Quote-Remote $RemoteSh)"
  if ($CheckOnly) { $runCmd += ' --check' }

  $remoteLines = New-Object 'System.Collections.Generic.List[string]'
  if ($usePutty) {
    & $PlinkExe @puttyCommon $Target $runCmd | ForEach-Object {
      $s = [string]$_; Write-Host "      $s"; $remoteLines.Add($s)
    }
    $rc = $LASTEXITCODE
  } else {
    & ssh @sshOpts $Target $runCmd | ForEach-Object {
      $s = [string]$_; Write-Host "      $s"; $remoteLines.Add($s)
    }
    $rc = $LASTEXITCODE
  }
  if ($rc -ne 0) { Fail "服务器备份失败（退出码 $rc），详见上面的输出" }

  $shaRemote = ''
  $remoteFileActual = $RemoteFile
  foreach ($line in $remoteLines) {
    if ($line -match '^SHA256=([0-9A-Fa-f]{64})') { $shaRemote = $Matches[1] }
    if ($line -match '^REMOTE_FILE=(.+)$') { $remoteFileActual = $Matches[1].Trim() }
  }
  if ($CheckOnly) {
    Ok '连接检查通过（未导出数据）'
    return
  }
  $dumpDone = $true

  Write-Host ''
  Write-Host '[4/4] 下载并校验备份文件...' -ForegroundColor Cyan
  New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
  $finalPath = Get-NonClobberName $OutputDir $LocalName
  $localDump = Join-Path ([IO.Path]::GetTempPath()) ("qgtest-lottery-$Stamp.sql")
  if (Test-Path -LiteralPath $localDump) { Remove-Item -LiteralPath $localDump -Force }

  $null = Copy-Down $remoteFileActual $localDump
  $rc = $LASTEXITCODE
  if ($rc -ne 0) { Fail "下载备份文件失败（退出码 $rc）" }
  if (-not (Test-Path -LiteralPath $localDump) -or (Get-Item -LiteralPath $localDump).Length -le 0) {
    Fail '下载的备份文件不存在或为空'
  }

  $hashLocal = (Get-FileHash -LiteralPath $localDump -Algorithm SHA256).Hash.ToUpper()
  if ($shaRemote) {
    if ($hashLocal -ne $shaRemote.ToUpper()) {
      Fail "SHA256 校验不一致：本地 $hashLocal / 服务器 $shaRemote.ToUpper()。文件未落盘，服务器临时文件已保留"
    }
    Ok "SHA256 校验一致：$hashLocal"
  } else {
    Warn "服务器没返回 SHA256，仅记录本地哈希：$hashLocal"
  }

  Move-Item -LiteralPath $localDump -Destination $finalPath -Force
  $finalSize = (Get-Item -LiteralPath $finalPath).Length
  $leaf = Split-Path -Leaf $finalPath
  $shaPath = "$finalPath.sha256"
  [IO.File]::WriteAllText($shaPath, ("{0}  {1}`n" -f $hashLocal, $leaf), (New-Object Text.UTF8Encoding $false))
  $downloadOk = $true

  Write-Host ''
  Write-Host '==================================================' -ForegroundColor Green
  Write-Host '  备份完成' -ForegroundColor Green
  Write-Host '==================================================' -ForegroundColor Green
  Info "SQL    : $finalPath（$([math]::Round($finalSize / 1MB, 2)) MB）"
  Info "SHA256 : $shaPath"
  if ($KeepRemote) { Info "服务器副本 : $remoteFileActual（--keep-remote / keepRemote=true）" }
}
finally {
  # 远端清理：脚本/凭据总是删；dump 只在“下载并校验成功且不要求保留”时删
  if ($remoteTouched) {
    $rmList = @($RemoteSh)
    if ($dbPassPresent) { $rmList += $RemoteCred }
    if ($downloadOk -and -not $KeepRemote) { $rmList += $RemoteFile }
    Remove-RemoteFiles $rmList
    if ($dumpDone -and -not $downloadOk) {
      Write-Host ''
      Warn "备份文件未下载成功，服务器临时文件已保留：$RemoteFile"
      Warn "可在服务器上手动取回，或确认无用后删除：rm -f $(Quote-Remote $RemoteFile)"
    }
  }

  # 本地临时文件清理
  foreach ($f in @($shTmp, $credLocal, $pwFileLocal)) {
    if ($f -and (Test-Path -LiteralPath $f)) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
  }
  if ($localDump -and (Test-Path -LiteralPath $localDump) -and -not $downloadOk) {
    # 校验失败/未完成时保留本地临时文件，方便排查；成功时已被 Move-Item 移走
    Warn "本地临时文件保留：$localDump"
  }
  if ($KeyTmp -and (Test-Path -LiteralPath $KeyTmp)) { Remove-Item -LiteralPath $KeyTmp -Force -ErrorAction SilentlyContinue }
}
