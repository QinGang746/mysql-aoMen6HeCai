-- ============================================================
-- lottery_17 功能批次4：观察工具 + 运维（预测决策页新增 3 Tab）
-- 内容：
--   1) 重号邻号连号 system.decision.pattern
--   2) 号码同现 system.decision.cooccur
--   3) 数据健康 system.decision.health
--   4) 回填：已有 system.decision 页面授权用户补 3 Tab（当前预计 0 行；超管直通）
-- 幂等：重复执行安全。不默认给 admin/user 授权。无表结构变更。
-- 回滚：
--   DELETE FROM conf_user_system_menu WHERE menu_code IN ('system.decision.pattern','system.decision.cooccur','system.decision.health');
--   DELETE FROM conf_menu WHERE code IN ('system.decision.pattern','system.decision.cooccur','system.decision.health');
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES
  ('system.decision.pattern', 'system.decision', '重号邻号连号', NULL, 'tab', 'system', 36, 1, 1),
  ('system.decision.cooccur', 'system.decision', '号码同现',     NULL, 'tab', 'system', 37, 1, 1),
  ('system.decision.health',  'system.decision', '数据健康',     NULL, 'tab', 'system', 38, 1, 1)
ON DUPLICATE KEY UPDATE
  parent_code = VALUES(parent_code), title = VALUES(title), path = VALUES(path),
  menu_type = VALUES(menu_type), menu_scope = VALUES(menu_scope),
  sort_order = VALUES(sort_order), status = VALUES(status), mobile_visible = VALUES(mobile_visible);

INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.pattern', NULL FROM conf_user_system_menu WHERE menu_code = 'system.decision'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.cooccur', NULL FROM conf_user_system_menu WHERE menu_code = 'system.decision'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.health', NULL FROM conf_user_system_menu WHERE menu_code = 'system.decision'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);