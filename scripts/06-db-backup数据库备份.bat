@echo off
rem ============================================================
rem  06-db-backup数据库备份.bat —— 备份 lottery 库并下载到本机
rem ------------------------------------------------------------
rem  做什么：SSH 登录服务器 → mysqldump 备份 → 下载 .sql → 校验 SHA256
rem  配置  ：06-db-backup.config.json（同目录）
rem            host / user / port / password 或 keyFile = SSH 登录
rem            db.*       = MySQL 地址 / 账号 / 库名
rem            outputDir  = 本机下载目录
rem  用法  ：
rem      双击                                      按配置备份并下载
rem      06-db-backup数据库备份.bat --check         只检查连接，不导出
rem      06-db-backup数据库备份.bat --keep-remote   服务器上也保留一份
rem      06-db-backup数据库备份.bat --output "D:\其它目录"  临时覆盖输出目录
rem  逻辑  ：见 06-db-backup.ps1（本机）和 06-db-backup.sh（服务器执行）
rem ============================================================
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%06-db-backup.ps1" -ConfigPath "%HERE%06-db-backup.config.json" %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (echo [完成] 数据库备份结束) else (echo [失败] 退出码 %RC%，请看上面的输出)
echo 按任意键继续...
pause >nul
endlocal & exit /b %RC%
