@echo off
rem ============================================================
rem  03-fetch拉全部开奖数据.bat —— 从 2020 年拉到今年（首次初始化/全量刷新用，慢）
rem ------------------------------------------------------------
rem  做什么：对 2020 年到当前年份「每一年」各请求一次，按 id 增量合并到
rem          data-history\历史开奖记录-{年份}.txt
rem          可重复执行，已有记录不会被改动。
rem  依赖  ：pip install requests
rem  退出码：0 成功；1 有年份失败（失败年份保留原文件）；2 参数错误
rem  其他  ：想拉别的范围直接用命令行，例如
rem            python scripts\03-fetch_data.py --year 2025
rem            python scripts\03-fetch_data.py --years 2020-2026
rem ============================================================
setlocal
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
cd /d "%~dp0.."
echo ============================================================
echo   拉取 2020 年至今全部开奖数据   %date% %time%
echo ============================================================
python scripts\03-fetch_data.py --since 2020
set "RC=%ERRORLEVEL%"
echo.
echo [提示] 运行结束，退出码 %RC%（0=成功，1=有年份失败，2=参数错误）
echo 按任意键继续...
pause >nul
endlocal & exit /b %RC%
