-- =============================================================================
-- lottery_18 重点关注平台标签
--   platform_info 增加 plat_focus（1=重点关注平台，0=普通）
--   用于「平台信息 / 生肖提取器 / 平台优劣 / 平台预测 / 历史比例 / 重点推荐-是否上车」
--   的「重点关注平台」Tab 过滤。
-- 幂等：可重复执行
-- 回滚：
--   ALTER TABLE platform_info DROP INDEX idx_plat_focus;
--   ALTER TABLE platform_info DROP COLUMN plat_focus;
-- =============================================================================
SET NAMES utf8mb4;
USE lottery;

-- ---------- 1. 字段 ----------
SET @has_col := (SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'platform_info' AND COLUMN_NAME = 'plat_focus');
SET @ddl := IF(@has_col = 0,
  'ALTER TABLE `platform_info` ADD COLUMN `plat_focus` tinyint(1) NOT NULL DEFAULT 0 COMMENT ''重点关注平台：1=是 0=否''',
  'SELECT 1');
PREPARE st FROM @ddl; EXECUTE st; DEALLOCATE PREPARE st;

-- ---------- 2. 索引 ----------
SET @has_idx := (SELECT COUNT(*) FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'platform_info' AND INDEX_NAME = 'idx_plat_focus');
SET @ddl2 := IF(@has_idx = 0,
  'ALTER TABLE `platform_info` ADD INDEX `idx_plat_focus` (`plat_focus`)',
  'SELECT 1');
PREPARE st2 FROM @ddl2; EXECUTE st2; DEALLOCATE PREPARE st2;

-- ---------- 验证 ----------
SELECT plat_focus, COUNT(*) n FROM platform_info WHERE deleted_at IS NULL GROUP BY plat_focus;
