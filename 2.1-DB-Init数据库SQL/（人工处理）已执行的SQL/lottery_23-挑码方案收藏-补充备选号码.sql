-- 挑码工具 · 方案收藏（按用户保存购买思路，支持勾选多个方案合并取号）
-- 执行顺序：新建表，无历史数据变更。
CREATE TABLE IF NOT EXISTS conf_pick_scheme (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id BIGINT UNSIGNED NOT NULL COMMENT '创建者 conf_user_account.id',
  name VARCHAR(60) NOT NULL COMMENT '方案名称',
  lunar_year SMALLINT UNSIGNED NOT NULL COMMENT '保存时使用的农历年（决定生肖/五行映射）',
  conditions_json JSON NOT NULL COMMENT '挑码条件快照 PickConditions',
  numbers_text VARCHAR(255) NOT NULL COMMENT '保存时的精准号码（两位逗号分隔）',
  number_count TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '号码个数',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_user_created (user_id, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='挑码工具方案收藏';


-- 挑码方案收藏：补充「备选号码（满足任意条件）」快照。
-- 之前只保存了精准号码；执行后 GET 会返回 both，旧行用脚本按条件回填。
SET @sql = (SELECT IF(COUNT(*) = 0,
  'ALTER TABLE conf_pick_scheme ADD COLUMN any_numbers_text VARCHAR(255) NULL COMMENT ''保存时的备选号码（满足任意条件，两位逗号分隔）'' AFTER numbers_text',
  'SELECT 1')
  FROM information_schema.columns
  WHERE table_schema = DATABASE() AND table_name = 'conf_pick_scheme' AND column_name = 'any_numbers_text');
PREPARE s1 FROM @sql; EXECUTE s1; DEALLOCATE PREPARE s1;

SET @sql2 = (SELECT IF(COUNT(*) = 0,
  'ALTER TABLE conf_pick_scheme ADD COLUMN any_count TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT ''备选号码个数'' AFTER any_numbers_text',
  'SELECT 1')
  FROM information_schema.columns
  WHERE table_schema = DATABASE() AND table_name = 'conf_pick_scheme' AND column_name = 'any_count');
PREPARE s2 FROM @sql2; EXECUTE s2; DEALLOCATE PREPARE s2;
