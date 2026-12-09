@echo off
rem ============================================================
rem  02-server-upgrade服务器升级.bat —— 服务器一键升级
rem ------------------------------------------------------------
rem  做什么：把 02-server-upgrade.sh 传到服务器并执行（出现交互菜单）
rem  配置  ：02-server-upgrade.config.json（同目录）
rem            host     = 服务器公网 IP（留空会提示输入一次并写回）
rem            user     = SSH 用户（默认 root）
rem            port     = SSH 端口（默认 22）
rem            password = SSH 密码（填了自动登录；留空手动输入）
rem            keyFile  = 私钥路径（可选）
rem  用法  ：
rem      双击                            打开升级菜单（1 完整升级 / 2 只跑 SQL / 3 只换代码 / 4 回滚 / 5 状态）
rem      02-server-upgrade服务器升级.bat --status     查看状态
rem      02-server-upgrade服务器升级.bat --sql-only   只执行 qgTest-files 下的 SQL
rem      02-server-upgrade服务器升级.bat --code-only  只升级代码包
rem      02-server-upgrade服务器升级.bat --auto       完整升级，全自动不询问
rem  逻辑  ：见 02-server-upgrade.ps1（本机上传）和 02-server-upgrade.sh（服务器执行）
rem ============================================================
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%02-server-upgrade.ps1" -ConfigPath "%HERE%02-server-upgrade.config.json" %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (echo [完成] 升级脚本执行结束) else (echo [失败] 退出码 %RC%，请看上面的输出)
echo 按任意键继续...
pause >nul
endlocal & exit /b %RC%
