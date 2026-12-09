-- ============================================================
-- lottery_15 功能批次2：预测决策页（系统管理 · 二级页面）
-- 内容：
--   1) 新增二级页面 system.decision「预测决策」，挂 group.system，sort 30（排在重点关注·系统版 20 之后）
--   2) 页内 3 个 Tab：反向明灯榜 / 杀肖准确率 / 信号日报（menu_type=tab，path=NULL）
--   3) 回填：已有 system.decision 页面系统授权的用户补 3 个 Tab（当前预计 0 行；超管直通）
-- 敏感级别：menu_scope=system（继承系统管理分组），非超管需在「系统授权」显式勾选。
-- 幂等：重复执行安全。不默认给 admin/user 授权。
-- 回滚：
--   DELETE FROM conf_user_system_menu WHERE menu_code LIKE 'system.decision%';
--   DELETE FROM conf_menu WHERE code LIKE 'system.decision%';
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

-- 1) 预测决策页面
INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES ('system.decision', 'group.system', '预测决策', '/system/decision', 'item', 'system', 30, 1, 1)
ON DUPLICATE KEY UPDATE
  parent_code = VALUES(parent_code), title = VALUES(title), path = VALUES(path),
  menu_type = VALUES(menu_type), menu_scope = VALUES(menu_scope),
  sort_order = VALUES(sort_order), status = VALUES(status), mobile_visible = VALUES(mobile_visible);

-- 2) 页内 Tab
INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES
  ('system.decision.contrarian', 'system.decision', '反向明灯榜', NULL, 'tab', 'system', 31, 1, 1),
  ('system.decision.kill',       'system.decision', '杀肖准确率', NULL, 'tab', 'system', 32, 1, 1),
  ('system.decision.daily',      'system.decision', '信号日报',   NULL, 'tab', 'system', 33, 1, 1)
ON DUPLICATE KEY UPDATE
  parent_code = VALUES(parent_code), title = VALUES(title), path = VALUES(path),
  menu_type = VALUES(menu_type), menu_scope = VALUES(menu_scope),
  sort_order = VALUES(sort_order), status = VALUES(status), mobile_visible = VALUES(mobile_visible);

-- 3) 已有页面授权用户回填 Tab
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.contrarian', NULL FROM conf_user_system_menu WHERE menu_code = 'system.decision'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.kill', NULL FROM conf_user_system_menu WHERE menu_code = 'system.decision'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.daily', NULL FROM conf_user_system_menu WHERE menu_code = 'system.decision'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);