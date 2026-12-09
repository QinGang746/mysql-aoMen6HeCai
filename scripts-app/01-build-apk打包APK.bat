@echo off
rem ============================================================
rem  01-build-apk打包APK.bat —— 一键打包数据看板 App（APK）
rem ------------------------------------------------------------
rem  做什么：检查 JDK / Android SDK → npm run sync:android
rem          → gradlew assembleDebug/Release → 复制 APK 到输出目录
rem  配置  ：01-build-apk.config.json（同目录）
rem            appDir / outputDir = 工程目录 / 产物目录
rem            serverUrl          = 同步时覆盖的服务器地址
rem            build.debug/release、signing.* = 构建与签名
rem  用法  ：
rem      双击                                     按配置打包（默认只打 debug）
rem      01-build-apk打包APK.bat --check           只检查环境
rem      01-build-apk打包APK.bat --release         只打 release（需签名配置）
rem      01-build-apk打包APK.bat --both            同时打 debug + release
rem      01-build-apk打包APK.bat --no-sync         跳过 Capacitor 同步
rem      01-build-apk打包APK.bat --clean           构建前先 gradlew clean
rem      01-build-apk打包APK.bat --output "D:\x"   临时覆盖输出目录
rem  逻辑  ：见 01-build-apk.ps1
rem ============================================================
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%01-build-apk.ps1" -ConfigPath "%HERE%01-build-apk.config.json" %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (echo [完成] APK 打包结束) else (echo [失败] 退出码 %RC%，请看上面的输出)
echo 按任意键继续...
pause >nul
endlocal & exit /b %RC%
