-- ============================================================
-- lottery_18 平台信息：自动采集能力标签字段 fetch_tag
-- 用途：给平台栏目打「分类/标签」，标识自动获取能力，供列表筛选与人工维护。
-- 取值（由「一键打标」按真实抓取+解析结果写入，也可人工改）：
--   可自动获取   抓取+解析成功，有可入库期段
--   自动获取失败 抓到正文、有期号但解析不出（格式待适配）
--   地址待适配   抓到页面但全文无期号（壳/SPA/根地址/列表页）
--   连接失败     网络层失败（超时/fetch failed/HTTP 错误）
--   不支持采集   类型不支持或无网址
-- 幂等：information_schema 检查后条件加列，重复执行安全。
-- 回滚：ALTER TABLE platform_info DROP COLUMN fetch_tag;
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='fetch_tag');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN fetch_tag VARCHAR(32) NULL COMMENT ''自动采集能力标签'' AFTER api_last_draw', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;