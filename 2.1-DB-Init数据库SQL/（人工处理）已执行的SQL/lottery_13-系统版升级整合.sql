-- ============================================================
-- lottery_26 重点关注·系统版 升级整合（版本升级用，单文件可重放）
-- 整合内容（按执行顺序）：
--   段A 号码对照五行字段：conf_number_map 加 wuxing 列 + 按农历年从开奖数据反推
--       （口径：五行按「号码×农历年」从开奖数据维护，跨年随生肖轮转；
--        未覆盖年份为 NULL，前端显示空态。注意：不是按号码固定——
--        固定口径与实际轮转数据冲突，已废弃，勿混入。）
--   段B 重点关注·系统版：菜单 + conf_insight_rule_sys + conf_user_insight_rule + 系统域 KV
--   段C 信号总表 Tab 权限菜单
--   段D 停用系统版总览 Tab 权限
--   段E 停用系统版日历效应 Tab + 位置遗漏规则
-- 幂等：全部条件跳过 / no-op 设计，重复执行安全。
-- 前置依赖：lottery_21-数据雷达全量整合.sql（业务版基线）。
-- ============================================================
USE lottery;

-- ========== 段A 号码对照五行字段 ==========
SET NAMES utf8mb4;
SET @has_wuxing := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = 'lottery' AND TABLE_NAME = 'conf_number_map' AND COLUMN_NAME = 'wuxing'
);
SET @ddl := IF(@has_wuxing = 0,
  'ALTER TABLE `conf_number_map` ADD COLUMN `wuxing` CHAR(1) NULL AFTER `color`',
  'SELECT ''wuxing column exists, skip ALTER'' AS msg');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 按农历年从开奖数据反推五行（每年内号码五行一致，取 MIN 聚合；未覆盖年份保持 NULL）
UPDATE conf_number_map m
JOIN (
  SELECT lunar_year, special_number, MIN(special_wuxing) AS w
    FROM draw_history
   WHERE status = 1 AND special_wuxing IS NOT NULL
   GROUP BY lunar_year, special_number
) d
  ON d.lunar_year = m.lunar_year AND d.special_number = m.num
SET m.wuxing = d.w;

-- ========== 段B 重点关注·系统版 ==========
INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES
  ('system.insights',            'group.system',   '重点关注·系统版', '/system/insights', 'item',   'system', 20, 1, 1),
  ('system.insights.overview',   'system.insights', '总览',     NULL, 'tab',    'system', 21, 1, 1),
  ('system.insights.omission',   'system.insights', '遗漏信号', NULL, 'tab',    'system', 22, 1, 1),
  ('system.insights.streak',     'system.insights', '平台连势', NULL, 'tab',    'system', 23, 1, 1),
  ('system.insights.consensus',  'system.insights', '群体智能', NULL, 'tab',    'system', 24, 1, 1),
  ('system.insights.turning',    'system.insights', '平台拐点', NULL, 'tab',    'system', 25, 1, 1),
  ('system.insights.compound',   'system.insights', '复合遗漏', NULL, 'tab',    'system', 26, 1, 1),
  ('system.insights.calendar',   'system.insights', '日历效应', NULL, 'tab',    'system', 27, 1, 1),
  ('system.insights.backtest',   'system.insights', '策略回测', NULL, 'tab',    'system', 28, 1, 1),
  ('system.insights.settings',   'system.insights', '阈值设置', NULL, 'action', 'system', 85, 1, 1)
ON DUPLICATE KEY UPDATE title = VALUES(title);

CREATE TABLE IF NOT EXISTS conf_insight_rule_sys (
  id int unsigned NOT NULL AUTO_INCREMENT,
  rule_key varchar(64) NOT NULL,
  rule_group ENUM('omission','streak','consensus','turning','compound','calendar','backtest') NOT NULL,
  category varchar(32) DEFAULT NULL,
  label varchar(50) NOT NULL,
  threshold int unsigned NOT NULL DEFAULT 30,
  enabled tinyint unsigned NOT NULL DEFAULT 1,
  sort_order smallint unsigned NOT NULL DEFAULT 0,
  updated_by bigint unsigned DEFAULT NULL,
  updated_at datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_rule_key (rule_key),
  KEY idx_group (rule_group)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 系统域规则：以业务域当前配置为起点克隆（首建时；已存在数据不覆盖）
INSERT INTO conf_insight_rule_sys (rule_key, rule_group, category, label, threshold, enabled, sort_order)
SELECT rule_key, rule_group, category, label, threshold, enabled, sort_order
  FROM conf_insight_rule
ON DUPLICATE KEY UPDATE rule_key = VALUES(rule_key);

CREATE TABLE IF NOT EXISTS conf_user_insight_rule (
  user_id bigint unsigned NOT NULL,
  scope ENUM('business','system') NOT NULL DEFAULT 'system',
  rule_key varchar(64) NOT NULL,
  threshold int unsigned NOT NULL,
  enabled tinyint unsigned NOT NULL DEFAULT 1,
  updated_by bigint unsigned DEFAULT NULL,
  updated_at datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (user_id, scope, rule_key),
  KEY idx_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

INSERT INTO conf_system_setting (setting_key, setting_value, updated_by)
VALUES ('sys_insight_sensitivity', 'standard', NULL)
ON DUPLICATE KEY UPDATE setting_key = setting_key;

INSERT INTO conf_system_setting (setting_key, setting_value, updated_by)
VALUES ('sys_insight_grade_bounds',
        '{"low":{"watch":90,"high":130},"standard":{"watch":75,"high":110},"high":{"watch":50,"high":100}}',
        NULL)
ON DUPLICATE KEY UPDATE setting_key = setting_key;

-- ========== 段C 信号总表 Tab 权限 ==========
INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES ('system.insights.signals', 'system.insights', '信号总表', NULL, 'tab', 'system', 29, 1, 1)
ON DUPLICATE KEY UPDATE title = VALUES(title);

-- ========== 段D 停用系统版总览 Tab 权限 ==========
UPDATE conf_menu SET status = 0 WHERE code = 'system.insights.overview';

-- ========== 段E 停用系统版日历效应 Tab + 位置遗漏规则 ==========
UPDATE conf_menu SET status = 0 WHERE code = 'system.insights.calendar';
UPDATE conf_insight_rule_sys SET enabled = 0, updated_by = NULL WHERE rule_key = 'calendar.position';

-- ========== 核验 ==========
SELECT wuxing, COUNT(*) FROM conf_number_map WHERE lunar_year = 2026 GROUP BY wuxing;
SELECT code, title, status FROM conf_menu WHERE parent_code = 'system.insights' ORDER BY sort_order;
SELECT COUNT(*) AS sys_rule_count FROM conf_insight_rule_sys;
SELECT setting_key, setting_value FROM conf_system_setting WHERE setting_key LIKE 'sys_insight%';
