@echo off
rem ============================================================
rem  03-setup-env检查并安装环境.bat —— App 本地构建环境一键检查/安装
rem ------------------------------------------------------------
rem  做什么：检查 Node.js 24 / JDK 21 / Android SDK
rem          → 缺什么用 winget 或官方下载安装
rem          → 配置 JAVA_HOME / ANDROID_HOME / ANDROID_SDK_ROOT / PATH
rem          → 可选安装 iTunes、Sideloadly
rem  配置  ：03-setup-env.config.json（同目录）
rem  用法  ：
rem      双击                                 交互式检查 + 安装缺失项
rem      03-setup-env检查并安装环境.bat --check 只检查，不安装、不改环境变量
rem      03-setup-env检查并安装环境.bat --yes   所有安装确认自动按 Y
rem      03-setup-env检查并安装环境.bat --skip-ios  跳过 iTunes/Sideloadly 检查
rem  注意  ：安装 JDK/Node/iTunes 可能弹 UAC；失败时右键本 bat →
rem          「以管理员身份运行」。
rem          iPhone 的 IPA 仍由 GitHub Actions 云构建，见 02-ios-cloud-build.md。
rem  逻辑  ：见 03-setup-env.ps1
rem ============================================================
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%03-setup-env.ps1" -ConfigPath "%HERE%03-setup-env.config.json" %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (echo [完成] 环境检查/安装结束) else (echo [失败] 退出码 %RC%，请看上面的输出)
echo 按任意键继续...
pause >nul
endlocal & exit /b %RC%
