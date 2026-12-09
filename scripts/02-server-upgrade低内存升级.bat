@echo off
rem ============================================================
rem  02-server-upgrade低内存升级.bat —— 服务器升级（低内存模式）
rem ------------------------------------------------------------
rem  和 02-server-upgrade服务器升级.bat 完全一样，只是构建阶段更省内存：
rem    heap 从 1000 降到 800（NODE_OPTIONS=--max-old-space-size=800）
rem    构建期间暂停 MySQL（释放约 500MB），构建结束自动恢复
rem  适合 2 核 2G 的机器；参数与主脚本一致：
rem    双击                             打开升级菜单
rem    02-server-upgrade低内存升级.bat --status
rem    02-server-upgrade低内存升级.bat --code-only --yes
rem    02-server-upgrade低内存升级.bat --auto
rem  说明：2 核机器上 Next 构建并发本来就是 1（cpus = 核数-1），无需额外设置。
rem ============================================================
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%02-server-upgrade.ps1" -ConfigPath "%HERE%02-server-upgrade.config.json" --lowmem %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (echo [完成] 低内存模式执行结束) else (echo [失败] 退出码 %RC%，请看上面的输出)
echo 按任意键继续...
pause >nul
endlocal & exit /b %RC%
