-- ============================================================
-- lottery_16 功能批次3：方案篮 + 自选收藏（预测决策页新增 2 Tab）
-- 内容：
--   1) 新表 conf_user_favorite（用户收藏：平台/栏目/号码/生肖），唯一键 (user_id, fav_type, fav_key)
--   2) 预测决策页新增 2 Tab：方案篮 system.decision.basket / 自选收藏 system.decision.favorite
--   3) 回填：已有 system.decision 页面授权用户补 2 Tab（当前预计 0 行；超管直通）
-- 幂等：重复执行安全。不默认给 admin/user 授权。
-- 回滚：
--   DELETE FROM conf_user_system_menu WHERE menu_code IN ('system.decision.basket','system.decision.favorite');
--   DELETE FROM conf_menu WHERE code IN ('system.decision.basket','system.decision.favorite');
--   DROP TABLE IF EXISTS conf_user_favorite;
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

-- 1) 用户收藏表
CREATE TABLE IF NOT EXISTS conf_user_favorite (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id BIGINT UNSIGNED NOT NULL COMMENT '收藏者 conf_user_account.id',
  fav_type VARCHAR(16) NOT NULL COMMENT 'platform / channel / number / zodiac',
  fav_key VARCHAR(64) NOT NULL COMMENT '平台名 / 栏目pid / 号码label / 生肖',
  fav_label VARCHAR(64) NULL COMMENT '展示名',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_user_fav (user_id, fav_type, fav_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户自选收藏';

-- 2) 预测决策页新增 Tab
INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES
  ('system.decision.basket',   'system.decision', '方案篮',   NULL, 'tab', 'system', 34, 1, 1),
  ('system.decision.favorite', 'system.decision', '自选收藏', NULL, 'tab', 'system', 35, 1, 1)
ON DUPLICATE KEY UPDATE
  parent_code = VALUES(parent_code), title = VALUES(title), path = VALUES(path),
  menu_type = VALUES(menu_type), menu_scope = VALUES(menu_scope),
  sort_order = VALUES(sort_order), status = VALUES(status), mobile_visible = VALUES(mobile_visible);

-- 3) 已有页面授权用户回填 Tab
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.basket', NULL FROM conf_user_system_menu WHERE menu_code = 'system.decision'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.favorite', NULL FROM conf_user_system_menu WHERE menu_code = 'system.decision'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);