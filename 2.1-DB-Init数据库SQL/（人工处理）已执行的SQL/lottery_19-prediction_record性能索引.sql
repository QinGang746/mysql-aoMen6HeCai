-- ==============================================================================
-- lottery_24 prediction_record 性能索引（接口提速，配合代码侧 GROUP BY / 缓存改造）
-- 背景：prediction_record ≈5.5 万行，分析/排行/日导航查询 37% 全表扫描（EXPLAIN: ALL + temporary + filesort，
--   单条 0.85~4.8s）。现有 uk_record(draw_date,...) 只覆盖按单日查询；本文件补 3 个覆盖索引。
-- 幂等：information_schema 检查后条件建索引，重复执行安全。
-- 回滚：ALTER TABLE prediction_record DROP INDEX idx_alive_type_date_hit, DROP INDEX idx_platform_alive_date, DROP INDEX idx_name_channel_alive_date;
-- 执行时机：低峰期；5.5 万行建索引约 1~3 秒/个（本机 HDD 可能 10s 内）。
-- ==============================================================================
SET NAMES utf8mb4;
USE lottery;

-- ① 分析/排行/日导航主索引：deleted_at IS NULL + predict_type 过滤 + ORDER BY draw_date, hit_result
SET @c := (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='prediction_record' AND INDEX_NAME='idx_alive_type_date_hit');
SET @s := IF(@c=0, 'ALTER TABLE prediction_record ADD INDEX idx_alive_type_date_hit (deleted_at, predict_type, draw_date, hit_result)', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- ② 按平台取最新 / 栏目监控子查询（autofetch/monitor、admin/options 各数百次子查询 filesort）
SET @c := (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='prediction_record' AND INDEX_NAME='idx_platform_alive_date');
SET @s := IF(@c=0, 'ALTER TABLE prediction_record ADD INDEX idx_platform_alive_date (platform_id, deleted_at, draw_date DESC, id DESC)', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- ③ 按平台名+栏目名取最新（autofetch/monitor 走 name 版本）
SET @c := (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='prediction_record' AND INDEX_NAME='idx_name_channel_alive_date');
SET @s := IF(@c=0, 'ALTER TABLE prediction_record ADD INDEX idx_name_channel_alive_date (platform_name, channel_name, deleted_at, draw_date DESC, id DESC)', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- ④ 明灯/杀肖准确率聚合专用覆盖索引：WHERE deleted_at IS NULL AND hit_result IN(...) GROUP BY 渠道+类型 + SUM(hit_result='命中')
SET @c := (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='prediction_record' AND INDEX_NAME='idx_hit_agg');
SET @s := IF(@c=0, 'ALTER TABLE prediction_record ADD INDEX idx_hit_agg (deleted_at, hit_result, platform_id, predict_type, platform_name, channel_name)', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- 修正过期统计信息（InnoDB 估算偏差 44%~93%，影响优化器选计划）
ANALYZE TABLE prediction_record, conf_entry_check_stage, conf_fetch_pending;

-- 验证
SELECT INDEX_NAME, GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) cols FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='prediction_record' GROUP BY INDEX_NAME;