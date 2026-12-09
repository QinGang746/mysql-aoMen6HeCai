-- ============================================================
-- lottery_10 菜单敏感级别与系统管理分组
--
-- 目的：
--   1. conf_menu 增加 menu_scope（business / system）
--   2. 新增「系统管理」一级分组（仅超管可见）
--   3. 把「登录检查」移入系统管理，并标记为敏感菜单
--
-- 规则：
--   - 敏感级别支持 group / item / tab / action；
--   - 子项默认继承上级，页面标记 system 后其 Tab/操作权限自动敏感；
--   - 非超管在权限配置里看不到 system 菜单，也不能授予 system 权限；
--   - 本脚本不删除历史授权，只做菜单结构与敏感标记。
--
-- 幂等：可重复执行；只新增字段/分组并更新菜单归属和标记。
-- 执行前建议备份 conf_menu / conf_user_menu。
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

-- 1. 增加 menu_scope 字段
SET @has_col := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'conf_menu' AND COLUMN_NAME = 'menu_scope'
);
SET @sql := IF(@has_col = 0,
  'ALTER TABLE `conf_menu` ADD COLUMN `menu_scope` enum(''business'',''system'') NOT NULL DEFAULT ''business'' COMMENT ''business=业务菜单；system=敏感系统菜单'' AFTER `menu_type`',
  'SET @noop = 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 2. 新增「系统管理」分组（固定为敏感分组）
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `menu_scope`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('group.system', NULL, '系统管理', NULL, 'group', 'system', 90, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code`    = VALUES(`parent_code`),
  `title`          = VALUES(`title`),
  `path`           = VALUES(`path`),
  `menu_type`      = VALUES(`menu_type`),
  `menu_scope`     = 'system',
  `sort_order`     = VALUES(`sort_order`),
  `status`         = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);

-- 3. 登录检查移入系统管理，并标记为敏感页面
--    其下 Tab / 操作权限不需要逐个标记，运行时按父页面继承 system
UPDATE `conf_menu`
SET `parent_code` = 'group.system',
    `sort_order` = 10,
    `mobile_visible` = 0,
    `menu_scope` = 'system'
WHERE `code` = 'config.loginCheck';

-- 4. 校验：菜单结构 + 非超管历史授权（有输出时由超管决定是否收回）
SELECT `code`, `parent_code`, `title`, `menu_type`, `menu_scope`, `sort_order`, `status`
FROM `conf_menu`
WHERE `code` IN ('group.config', 'group.system', 'config.loginCheck')
   OR `parent_code` IN ('group.config', 'group.system', 'config.loginCheck')
ORDER BY `sort_order`, `id`;

SELECT u.`username`, u.`role`, um.`menu_code`
FROM `conf_user_menu` um
JOIN `conf_user_account` u ON u.`id` = um.`user_id`
WHERE u.`role` <> 'super_admin'
  AND (um.`menu_code` = 'config.loginCheck' OR um.`menu_code` LIKE 'config.loginCheck.%')
ORDER BY u.`username`, um.`menu_code`;
