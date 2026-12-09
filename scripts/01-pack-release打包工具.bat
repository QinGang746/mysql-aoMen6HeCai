@echo off
rem ============================================================
rem  01-pack-release打包工具.bat —— 把 Next.js 项目打包成服务器发版 zip
rem ------------------------------------------------------------
rem  配置：01-pack-release.config.json（同目录）
rem          outputDir = zip 输出目录
rem          sourceDir = 有 package.json 的项目目录（留空 = 当前目录）
rem  用法：
rem          01-pack-release打包工具.bat                 按 json 配置打包
rem          01-pack-release打包工具.bat "D:\其它目录"    临时覆盖输出目录
rem  逻辑：见 01-pack-release.ps1（所有提示都在那里输出）
rem  产物：<outputDir>\lottery-release-年月日-时分.zip（不覆盖旧包）
rem  下一步：把 zip 传到服务器 qgTest-upgradePacks/，再双击02-server-upgrade服务器升级.bat
rem ============================================================
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%01-pack-release.ps1" -ConfigPath "%HERE%01-pack-release.config.json" -WorkDir "%CD%" -OutputOverride "%~1"
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (echo [完成] 打包成功) else (echo [失败] 退出码 %RC%，请看上面的输出)
echo 按任意键继续...
pause >nul
endlocal & exit /b %RC%
