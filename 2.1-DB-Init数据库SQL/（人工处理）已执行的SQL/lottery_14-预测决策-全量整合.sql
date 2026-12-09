-- ============================================================
-- lottery_14 预测决策-全量整合（预测决策 + 系统版增强，单文件可重放）
-- 整合原 lottery_14~18 的净效果，按执行顺序分段：
--   段A 日历效应复活 + 系统版导出 action（原14）
--   段B 用户收藏表 conf_user_favorite（原16）
--   段C 预测决策 8 Tab 直接挂 system.insights 名下（原15/16/17 的 Tab，合并18的归属）
--   段D 清除独立页 system.decision 残留菜单行+授权（原18；已并入系统版，路由重定向到 /system/insights）
--   段E 回填：已有 system.insights 页面系统授权的用户补 日历Tab/导出action/8决策Tab
-- 最终菜单结构：重点关注·系统版 顶部 = 信号总表 + 开奖侧/预测侧/信号侧/工具侧（前端分类）。
--   开奖侧：遗漏信号/复合遗漏/日历效应/号码形态(pattern+cooccur)
--   预测侧：平台连势/群体智能/平台拐点/平台评测(contrarian+kill)
--   信号侧：信号日报/策略回测   工具侧：自选收藏/数据健康
--   方案篮并入「信号总表·回本测算」卡片（勾选信号合成），不再单独成 Tab；
--     权限码 system.decision.basket 保留作为该功能授权（段C 仍建此菜单行）。
--   信号总表新增「明灯」维度（contrarian，显著偏弱渠道打反），由前端聚合，无菜单变更。
-- 权限：决策 Tab 权限码仍为 system.decision.*（不变），分类仅前端分组，每视图单独授权。
-- 幂等：全部条件跳过 / ON DUPLICATE KEY / no-op 设计，重复执行安全。不默认给 admin/user 授权。
-- 前置依赖：lottery_13-系统版升级整合.sql（系统版基线）。
-- 回滚：
--   UPDATE conf_menu SET status=0 WHERE code='system.insights.calendar';
--   UPDATE conf_insight_rule_sys SET enabled=0 WHERE rule_key='calendar.position';
--   DELETE FROM conf_menu WHERE code='system.insights.export' OR code LIKE 'system.decision.%';
--   DELETE FROM conf_user_system_menu WHERE menu_code='system.insights.calendar' OR menu_code='system.insights.export' OR menu_code LIKE 'system.decision.%';
--   DROP TABLE IF EXISTS conf_user_favorite;
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

-- ========== 段A 日历效应复活 + 系统版导出 action ==========
UPDATE conf_menu SET status = 1 WHERE code = 'system.insights.calendar';
UPDATE conf_insight_rule_sys SET enabled = 1 WHERE rule_key = 'calendar.position';

INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES ('system.insights.export', 'system.insights', '导出 HTML/长图', NULL, 'action', 'system', 86, 1, 0)
ON DUPLICATE KEY UPDATE
  parent_code = VALUES(parent_code), title = VALUES(title), path = VALUES(path),
  menu_type = VALUES(menu_type), menu_scope = VALUES(menu_scope),
  sort_order = VALUES(sort_order), status = VALUES(status), mobile_visible = VALUES(mobile_visible);

-- ========== 段B 用户收藏表 ==========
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

-- ========== 段C 预测决策 8 Tab（直接挂 system.insights，权限码 system.decision.* 不变） ==========
INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES
  ('system.decision.contrarian', 'system.insights', '反向明灯榜',   NULL, 'tab', 'system', 31, 1, 1),
  ('system.decision.kill',       'system.insights', '杀肖准确率',   NULL, 'tab', 'system', 32, 1, 1),
  ('system.decision.daily',      'system.insights', '信号日报',     NULL, 'tab', 'system', 33, 1, 1),
  ('system.decision.basket',     'system.insights', '方案篮',       NULL, 'tab', 'system', 34, 1, 1),
  ('system.decision.favorite',   'system.insights', '自选收藏',     NULL, 'tab', 'system', 35, 1, 1),
  ('system.decision.pattern',    'system.insights', '重号邻号连号', NULL, 'tab', 'system', 36, 1, 1),
  ('system.decision.cooccur',    'system.insights', '号码同现',     NULL, 'tab', 'system', 37, 1, 1),
  ('system.decision.health',     'system.insights', '数据健康',     NULL, 'tab', 'system', 38, 1, 1)
ON DUPLICATE KEY UPDATE
  parent_code = VALUES(parent_code), title = VALUES(title), path = VALUES(path),
  menu_type = VALUES(menu_type), menu_scope = VALUES(menu_scope),
  sort_order = VALUES(sort_order), status = VALUES(status), mobile_visible = VALUES(mobile_visible);

-- ========== 段D 清除独立页 system.decision 残留（并入系统版后不再需要） ==========
DELETE FROM conf_user_system_menu WHERE menu_code = 'system.decision';
DELETE FROM conf_menu WHERE code = 'system.decision';

-- ========== 段E 回填已有 system.insights 页面授权用户 ==========
-- 日历 Tab
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.insights.calendar', NULL FROM conf_user_system_menu WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
-- 导出 action
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.insights.export', NULL FROM conf_user_system_menu WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
-- 8 决策 Tab
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.contrarian', NULL FROM conf_user_system_menu WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.kill', NULL FROM conf_user_system_menu WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.daily', NULL FROM conf_user_system_menu WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.basket', NULL FROM conf_user_system_menu WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.favorite', NULL FROM conf_user_system_menu WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.pattern', NULL FROM conf_user_system_menu WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.cooccur', NULL FROM conf_user_system_menu WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);
INSERT INTO conf_user_system_menu (user_id, menu_code, created_by)
SELECT user_id, 'system.decision.health', NULL FROM conf_user_system_menu WHERE menu_code = 'system.insights'
ON DUPLICATE KEY UPDATE menu_code = VALUES(menu_code);