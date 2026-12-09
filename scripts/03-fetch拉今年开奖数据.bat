@echo off
rem ============================================================
rem  03-fetch拉今年开奖数据.bat —— 只拉「今年」的历史开奖数据（日常更新用，快）
rem ------------------------------------------------------------
rem  做什么：调用接口拉取当前年份的开奖记录，按 id 增量合并到
rem          data-history\历史开奖记录-{年份}.txt
rem          只新增、不修改、不删除已有记录；年份自动取当前年。
rem  依赖  ：pip install requests
rem  退出码：0 成功；1 有年份失败；2 参数错误
rem  说明  ：接口较慢，一个年份可能要几分钟（超时可在 03-fetch_config.json 改）。
rem ============================================================
setlocal
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
cd /d "%~dp0.."
echo ============================================================
echo   拉取今年开奖数据   %date% %time%
echo ============================================================
python scripts\03-fetch_data.py
set "RC=%ERRORLEVEL%"
echo.
echo [提示] 运行结束，退出码 %RC%（0=成功，1=有年份失败，2=参数错误）
echo 按任意键继续...
pause >nul
endlocal & exit /b %RC%
