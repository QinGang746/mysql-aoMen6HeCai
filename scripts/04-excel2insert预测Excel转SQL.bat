@echo off
rem ============================================================
rem  04-excel2insert预测Excel转SQL.bat —— 预测 Excel 转 INSERT SQL
rem ------------------------------------------------------------
rem  做什么：把「历史记录：YY年-MM月.xlsx」转成往 prediction_record 导入的 .sql
rem          同名输出已存在时不覆盖，自动写成 -v2、-v3；无法判定类型的行写到
rem          同名「-跳过记录.txt」；语句是 ON DUPLICATE KEY UPDATE，可重复执行。
rem  依赖  ：pip install openpyxl
rem  用法  ：
rem      双击                              按同目录 04-excel2insert_config.json 处理
rem      04-excel2insert预测Excel转SQL.bat --input "D:\x\历史记录：26年-07月.xlsx" --output-dir "D:\out"
rem      可用参数：--config --input（可多次）--output-dir --name-pattern --table
rem  退出码：0 成功；1 参数/配置/文件错误；2 没有可录入的数据
rem ============================================================
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
set "PYTHONIOENCODING=utf-8"

python -I "%HERE%04-excel2insert.py" --config "%HERE%04-excel2insert_config.json" %*
set "RC=%ERRORLEVEL%"

echo.
if "%RC%"=="0" (
    echo [完成] 生成结束，退出码 0
) else (
    echo [失败] 退出码 %RC%，请看上面的输出
)
if not defined EXCEL2INSERT_NOPAUSE (
    echo 按任意键继续...
    pause >nul
)
endlocal & exit /b %RC%
