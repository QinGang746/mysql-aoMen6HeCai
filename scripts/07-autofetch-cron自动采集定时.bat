@echo off
rem ============================================================
rem  07-autofetch-cron自动采集定时.bat —— 一键配置服务器「自动采集」定时
rem ------------------------------------------------------------
rem  做什么：SSH 登录服务器，依次完成
rem          ① 检查/生成 cron 密钥（AUTOFETCH_CRON_SECRET 写入 .env.local）
rem          ② 按需重启 pm2 让密钥生效
rem          ③ 更新数据库 conf_system_setting（时间点 + 总开关）
rem          ④ 写入 crontab（按时间点调用 /api/system/autofetch/cron）
rem  配置：07-autofetch-cron.config.json（同目录）
rem          host / user / port / password 或 keyFile = SSH 登录
rem          paths.project / paths.mysqlHome         = 服务器目录
rem          runtime.pm2Name / appPort / restartPm2   = 运行参数
rem          autofetch.times / enabled / logFile      = 采集时间点与开关
rem  用法：
rem      双击                                    弹出菜单，按编号选择查询或配置
rem      07-...bat --show                        只查看当前配置（等价菜单 1）
rem      07-...bat --disable                     关闭定时（总开关=0 + 删除 crontab）
rem      07-...bat --test                        配置后立即触发一次采集（耗时几分钟）
rem      07-...bat --yes                         配置时不再询问，直接执行
rem  菜单里的查询分类（只读，不改任何东西）：
rem      1. 定时配置（数据库开关/时间点/密钥/crontab）
rem      2. 今日采集任务汇总
rem      3. 挂起区数量
rem      4. 平台采集状态
rem      5. 最近采集任务明细
rem      6. 今日预测落库统计
rem      7. cron 日志
rem  逻辑：见 07-autofetch-cron.ps1（本机上传）和 07-autofetch-cron.sh（服务器执行）
rem ============================================================
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%07-autofetch-cron.ps1" -ConfigPath "%HERE%07-autofetch-cron.config.json" %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (echo [完成] 自动采集定时配置结束) else (echo [失败] 退出码 %RC%，请看上面的输出)
echo 按任意键继续...
pause >nul
endlocal & exit /b %RC%