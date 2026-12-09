# 01-pack-release.ps1 - 由 01-pack-release打包工具.bat 调用，负责实际打包（本文件为 UTF-8 带 BOM，勿用无 BOM 保存）
param(
  [string]$ConfigPath,
  [string]$WorkDir,
  [string]$OutputOverride = ''
)
$ErrorActionPreference = 'Stop'
$sw = [Diagnostics.Stopwatch]::StartNew()
$TOTAL = 6

function Step($n, $msg) { Write-Host ''; Write-Host ("[{0}/{1}] {2}" -f $n, $TOTAL, $msg) -ForegroundColor Cyan }
function Info($m)  { Write-Host "      $m" }
function Ok($m)    { Write-Host "      [OK] $m" -ForegroundColor Green }
function Warn($m)  { Write-Host "      [提示] $m" -ForegroundColor Yellow }
function Fail($m)  { Write-Host ''; Write-Host "[错误] $m" -ForegroundColor Red; exit 1 }
function CountFiles($p) { (Get-ChildItem -LiteralPath $p -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object).Count }

Write-Host '==================================================' -ForegroundColor DarkGray
Write-Host '  数据看板项目 · 发版打包' -ForegroundColor White
Write-Host '  只打源码和配置，不含 node_modules / .next / .env.local' -ForegroundColor DarkGray
Write-Host '==================================================' -ForegroundColor DarkGray

# ---------- 1. 读取配置 ----------
Step 1 '读取配置并检查路径'
if (-not (Test-Path -LiteralPath $ConfigPath)) { Fail "找不到配置文件: $ConfigPath" }
$cfg = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
$out = if ($OutputOverride) { $OutputOverride } else { [string]$cfg.outputDir }
if (-not $out) { Fail '配置里的 outputDir 为空，请在 01-pack-release.config.json 里填写输出目录' }
$src = if ($cfg.sourceDir) { [string]$cfg.sourceDir } else { $WorkDir }
$src = $src.TrimEnd('\')
Info "配置文件 : $ConfigPath"
Info "源码目录 : $src"
Info "输出目录 : $out$(if ($OutputOverride) { '  (命令行参数覆盖)' })"

if (-not (Test-Path -LiteralPath "$src\package.json")) {
  Fail "源码目录里没有 package.json: $src`n       请在 01-pack-release.config.json 的 sourceDir 填项目目录（有 package.json 的那个）"
}
foreach ($d in 'app', 'components', 'lib') {
  if (-not (Test-Path -LiteralPath "$src\$d")) { Fail "源码目录缺少子目录: $src\$d" }
}
New-Item -ItemType Directory -Force -Path $out | Out-Null

$stamp = Get-Date -Format 'yyyyMMdd-HHmm'
$zip = Join-Path $out "lottery-release-$stamp.zip"
if (Test-Path -LiteralPath $zip) { Fail "同名 zip 已存在（同一分钟内重复打包）: $zip`n       等一分钟再试" }
$stage = Join-Path $env:TEMP "pack-release-$stamp-$PID"
New-Item -ItemType Directory -Force -Path $stage | Out-Null
Ok '路径检查通过'

try {
  # ---------- 2. 拷贝源码目录 ----------
  Step 2 '拷贝源码目录 (app / components / lib)'
  foreach ($d in 'app', 'components', 'lib') {
    robocopy "$src\$d" "$stage\$d" /MIR /XF *.tmp scripts-tmp-* /NFL /NDL /NJH /NJS | Out-Null
    if ($LASTEXITCODE -ge 8) { Fail "拷贝 $d 失败 (robocopy 代码 $LASTEXITCODE)" }
    Info ("{0,-11} {1} 个文件" -f $d, (CountFiles "$stage\$d"))
  }
  Ok '源码目录拷贝完成（已排除 *.tmp、scripts-tmp-* 临时文件）'

  # ---------- 3. 拷贝配置文件 ----------
  Step 3 '拷贝配置文件'
  foreach ($f in 'package.json', 'package-lock.json', 'next.config.ts', 'tsconfig.json', 'postcss.config.mjs', '.env.example', 'DEPLOY.md') {
    if (Test-Path -LiteralPath "$src\$f") { Copy-Item -LiteralPath "$src\$f" -Destination $stage -Force; Info "已拷贝 $f" }
    elseif ($f -eq '.env.example' -or $f -eq 'DEPLOY.md') { Info "无 $f（可选）" }
    else { Warn "缺少 $f" }
  }
  if (-not (Test-Path -LiteralPath "$stage\.env.example")) {
    $envText = "# 复制为 .env.local 并填写数据库配置（账号需要有写权限，预测录入页会写库）`nDB_HOST=127.0.0.1`nDB_PORT=3306`nDB_USER=your_user`nDB_PASSWORD=your_password`nDB_NAME=lottery`n"
    [IO.File]::WriteAllText("$stage\.env.example", $envText, (New-Object Text.UTF8Encoding $false))
    Warn '源码目录没有 .env.example，已自动生成默认模板'
  }
  Ok '配置文件处理完成'

  # ---------- 4. 处理锁文件 ----------
  Step 4 '处理 package-lock.json（替换内网 npm 源）'
  $lock = "$stage\package-lock.json"
  if (Test-Path -LiteralPath $lock) {
    $t = [IO.File]::ReadAllText($lock)
    $before = ([regex]::Matches($t, 'npm\.nie\.netease\.com')).Count
    $t = $t.Replace('https://npm.nie.netease.com/', 'https://registry.npmmirror.com/')
    $t = [regex]::Replace($t, '(https://registry\.npmmirror\.com/[^"]*)', { param($m) $m.Value.Replace('%2f', '/') })
    [IO.File]::WriteAllText($lock, $t, (New-Object Text.UTF8Encoding $false))
    $left = ([regex]::Matches($t, 'netease')).Count
    if ($left -gt 0) { Fail "替换后锁文件仍有 $left 处 netease 引用" }
    Info "网易内网源: 替换前 $before 处 -> 替换后 0 处"
    Ok '已替换为 registry.npmmirror.com（只改打包副本，项目原文件不动）'
  } else { Warn '没有 package-lock.json，跳过（服务器 npm ci 会失败，请检查）' }

  # ---------- 5. 压缩 ----------
  Step 5 '压缩为 zip'
  Push-Location $stage
  $items = Get-ChildItem -Force | ForEach-Object { $_.Name }
  Info ('打包条目: ' + ($items -join '  '))
  tar -a -c -f $zip @items
  $rc = $LASTEXITCODE
  Pop-Location
  if ($rc -ne 0) { Fail "压缩失败 (tar 代码 $rc)" }
  Ok '压缩完成'

  # ---------- 6. 自检 ----------
  Step 6 '打包后自检'
  $list = tar -tf $zip
  $bad = $list | Where-Object { $_ -match '(^|/)(node_modules|\.next)(/|$)|\.env\.local' }
  if ($bad) { Fail "zip 里出现了不该有的内容: $($bad | Select-Object -First 3)" }
  Ok '未包含 node_modules / .next / .env.local'
  # 只查"密码字段后面直接跟引号字面量"的写法（代码里的 password: string / process.env.X 不算）
  $pw = (Get-ChildItem -LiteralPath $stage -Recurse -File | Select-String -Pattern '(?i)(password|passwd|pwd)["'']?\s*[:=]\s*["''][^"'']{4,}["'']' -List | Where-Object { $_.Path -notmatch 'package-lock|\.env\.example' } | Measure-Object).Count
  if ($pw -gt 0) { Warn "有 $pw 个文件疑似含明文密码，请人工确认" } else { Ok '未发现疑似明文密码' }

  $sizeKB = [math]::Round((Get-Item -LiteralPath $zip).Length / 1KB)
  Write-Host ''
  Write-Host '==================================================' -ForegroundColor Green
  Write-Host '  打包成功' -ForegroundColor Green
  Write-Host "  文件 : $zip" -ForegroundColor Green
  Write-Host ("  大小 : {0} KB，共 {1} 个条目，用时 {2:N1} 秒" -f $sizeKB, $list.Count, $sw.Elapsed.TotalSeconds) -ForegroundColor Green
  Write-Host '==================================================' -ForegroundColor Green
  Write-Host ''
  Write-Host '下一步（上传 + 服务器升级）:' -ForegroundColor White
  Write-Host "  1) 把 zip 上传到 /usr/qgTest/qgTest-upgradePacks/"
  Write-Host "     scp `"$zip`" root@公网IP:/usr/qgTest/qgTest-upgradePacks/"
  Write-Host '  2) 双击 scripts\02-server-upgrade服务器升级.bat（或服务器上 bash /usr/qgTest/qgTest-upgrade.sh）'
  Write-Host '     它会：备份 -> 停服务 -> 执行 SQL -> 换代码 -> 构建 -> 重启 -> 验证'
}
finally {
  Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
}
