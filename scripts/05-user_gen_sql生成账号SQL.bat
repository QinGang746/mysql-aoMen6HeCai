@echo off
rem ============================================================
rem  05-user_gen_sql生成账号SQL.bat —— 生成用户账号 SQL（密码用 bcrypt 哈希，SQL 里没有明文）
rem ------------------------------------------------------------
rem  做什么：读 scripts\05-user_config.json 里的账号，生成往 conf_user_account
rem          写账号的 INSERT ... ON DUPLICATE KEY UPDATE，可重复执行。
rem          只生成 SQL，不连数据库；执行仍由你自己用 mysql 命令行完成。
rem  依赖  ：pip install bcrypt
rem  用法  ：
rem      05-user_gen_sql生成账号SQL.bat                    用默认配置生成
rem      05-user_gen_sql生成账号SQL.bat --print            只打印到屏幕，不写文件
rem      05-user_gen_sql生成账号SQL.bat --config x.json    指定配置
rem      05-user_gen_sql生成账号SQL.bat --out D:\x\u.sql  指定输出（已存在会覆盖）
rem  退出码：0 成功；2 配置有误或缺少依赖
rem ============================================================
setlocal
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
cd /d "%~dp0.."
echo ============================================================
echo   生成用户账号 SQL   %date% %time%
echo ============================================================
python scripts\05-user_gen_sql.py %*
set "RC=%ERRORLEVEL%"
echo.
echo [提示] 运行结束，退出码 %RC%（0=成功，2=配置有误或缺少依赖）
echo 按任意键继续...
pause >nul
endlocal & exit /b %RC%
