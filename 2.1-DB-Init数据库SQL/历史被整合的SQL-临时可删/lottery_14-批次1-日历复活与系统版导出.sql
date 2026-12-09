-- ============================================================
-- lottery_14 功能批次1：日历效应复活 + 系统版导出权限
-- 内容：
--   1) 启用系统版「日历效应」Tab：system.insights.calendar status 0→1（1 行）
--   2) 启用位置遗漏规则：conf_insight_rule_sys.calendar.position enabled 0→1（1 行）
--   3) 新增系统版导出 action：system.insights.export（HTML/长图共用；1 行）
--   4) 回填：已有系统版页面（system.insights）系统授权的用户补日历 Tab + 导出 action
--      （当前 conf_user_system_menu 为空，预计 0 行；超管角色直通无需授权）
-- 幂等：重复执行安全。不默认给 admin/user 授权。
-- 回滚：
--   UPDATE conf_menu SET status=0 WHERE code='system.insights.calendar';
--   UPDATE conf_insight_rule_sys SET enabled=0 WHERE rule_key='calendar.position';
--   DELETE FROM conf_menu WHERE code='system.insights.export';
--   DELETE FROM conf_user_system_menu WHERE menu_code IN ('system.insights.calendar','system.insights.export');
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

-- 1) 日历效应 Tab 启用
UPDATE conf_menu SET status = 1 WHERE code = 'system.insights.calendar';

-- 2) 位置遗漏规则启用
UPDATE conf_insight_rule_sys SET enabled = 1 WHERE rule_key = 'calendar.position';

-- 3) 系统版导出 action（HTML / 长图）
INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES ('system.insights.export', 'system.insights', '导出 HTML/长图', NULL, 'action', 'system', 86, 1, 0)
ON DUPLICATE KEY UPDATE
  parent_code = VALUES(parent_code), title = VALUES(title), path = VALUES(path),
  menu_type = VALUES(menu_type), menu_scope = VALUES(menu_scope),
  sort_order = VALUES(sort_order), status = VALUES(status), mobile_visible = VALUES(mobile_visible);

-- 4) 已有系统版页面授权的用户回填日历 Tab
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.insights.calendar', NULL
  FROM conf_user_system_menu
 WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);

-- 5) 已有系统版页面授权的用户回填导出 action
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.insights.export', NULL
  FROM conf_user_system_menu
 WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);