-- ============================================================
-- lottery_17 自动采集：platform_info 接口采集字段
-- 背景：自动采集代码（lib/fetch）直接读写 platform_info 的 api_* 字段
--   （另一开发机由其 lottery_14/15 加入；本机需补此迁移）。
--   lottery_16 已建 conf_fetch_task/log/pending（代码使用）；
--   conf_predict_source 代码未使用，可忽略。
-- 幂等：information_schema 检查后条件加列，重复执行安全。
-- 回滚：ALTER TABLE platform_info DROP COLUMN api_url, ...（7 列）
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

-- api_url 采集地址（专用，可改；空则用 plat_web_url）
SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_url');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_url VARCHAR(300) NULL COMMENT ''采集地址'' AFTER plat_web_url', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- api_enabled 是否启用接口采集
SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_enabled');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_enabled TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT ''1启用接口采集'' AFTER api_url', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- api_method 采集方式 forum_api / topic_html
SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_method');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_method VARCHAR(20) NULL COMMENT ''forum_api/topic_html'' AFTER api_enabled', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- api_content_label 正文匹配词
SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_content_label');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_content_label VARCHAR(100) NULL COMMENT ''正文匹配词'' AFTER api_method', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- api_per_page 单次拉取条数
SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_per_page');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_per_page INT UNSIGNED NOT NULL DEFAULT 30 COMMENT ''单次拉取条数'' AFTER api_content_label', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- api_last_fetch_at 上次成功采集时间
SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_last_fetch_at');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_last_fetch_at DATETIME NULL COMMENT ''上次采集时间'' AFTER api_per_page', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- api_last_draw 上次采到的最新期号
SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_last_draw');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_last_draw INT UNSIGNED NULL COMMENT ''上次最新期号'' AFTER api_last_fetch_at', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;