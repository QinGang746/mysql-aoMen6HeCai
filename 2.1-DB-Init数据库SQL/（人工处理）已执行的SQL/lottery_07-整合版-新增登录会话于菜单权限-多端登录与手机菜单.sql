-- ============================================================
-- lottery_07 ~ 10 整合版
-- 登录会话与菜单权限 + 预测记录唯一键 + 多端登录 + 预测查看
--
-- 由以下 4 个增量文件按依赖顺序整合（原文件保留，仍可单独执行）：
--   lottery_07-登录会话与菜单权限表.sql
--   lottery_08-预测记录唯一键去掉来源sheet.sql
--   lottery_09-多端登录与手机菜单.sql
--   lottery_10-新增预测查看菜单.sql
--
-- 适用：已经执行过 lottery_01 ~ 06（基础表）的库。
-- 执行前请备份：
--   prediction_record / conf_user_session / conf_user_login_log / conf_menu / conf_user_menu
--
-- 注意：
--   1) 08 会按新唯一键清理 prediction_record 的重复数据（未删除优先、id 最大的一条保留）；
--   2) 09 会清理同一账号、同一设备类型下的重复活跃会话（保留 1 desktop + 1 mobile）；
--   3) 07 的默认授权不包含后续新增的 platform.view，需在「权限配置」手动授权；
--   4) 旧库缺少的字段/索引会自动补齐，已存在则跳过；
--   5) 07 的默认授权逻辑会在执行时补齐角色默认菜单，重复执行前请确认。
--
-- 执行示例：
--   mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_07-10-整合版.sql"
-- ============================================================

SET NAMES utf8mb4;
USE lottery;

-- ============================================================
-- 第一部分：07 登录会话与菜单权限（建表）
-- ============================================================
-- 1. 在线会话
CREATE TABLE IF NOT EXISTS `conf_user_session` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `user_id` bigint unsigned NOT NULL COMMENT 'conf_user_account.id',
  `token_hash` char(64) NOT NULL COMMENT 'SHA-256(token)，不存明文 token',
  `login_log_id` bigint unsigned DEFAULT NULL COMMENT '对应登录记录',
  `ip` varchar(45) DEFAULT NULL,
  `user_agent` varchar(255) DEFAULT NULL,
  `device_type` varchar(16) NOT NULL DEFAULT 'desktop' COMMENT 'desktop/mobile',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `last_seen_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `expires_at` datetime NOT NULL,
  `revoked_at` datetime DEFAULT NULL,
  `revoke_reason` varchar(32) DEFAULT NULL COMMENT 'LOGOUT/KICKED/EXPIRED/PASSWORD_CHANGED/ADMIN',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_token_hash` (`token_hash`),
  KEY `idx_user_active` (`user_id`,`revoked_at`,`expires_at`),
  KEY `idx_user_device_active` (`user_id`,`device_type`,`revoked_at`),
  CONSTRAINT `fk_session_user` FOREIGN KEY (`user_id`) REFERENCES `conf_user_account` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户在线会话';

-- 2. 登录记录（成功/失败都记）
CREATE TABLE IF NOT EXISTS `conf_user_login_log` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `user_id` bigint unsigned DEFAULT NULL COMMENT '用户不存在时为空',
  `username` varchar(50) NOT NULL COMMENT '登录时输入的账号',
  `ip` varchar(45) DEFAULT NULL,
  `user_agent` varchar(255) DEFAULT NULL,
  `device_type` varchar(16) DEFAULT NULL COMMENT 'desktop/mobile',
  `result` varchar(16) NOT NULL COMMENT 'SUCCESS / FAIL',
  `reason` varchar(32) DEFAULT NULL COMMENT 'NO_USER/BAD_PASSWORD/DISABLED/LOCKED/RATE_LIMITED/ERROR',
  `session_id` bigint unsigned DEFAULT NULL,
  `duration_ms` int unsigned DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_username_time` (`username`,`created_at`),
  KEY `idx_ip_time` (`ip`,`created_at`),
  KEY `idx_result_time` (`result`,`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户登录记录';

-- 3. 菜单定义
CREATE TABLE IF NOT EXISTS `conf_menu` (
  `id` int unsigned NOT NULL AUTO_INCREMENT,
  `code` varchar(64) NOT NULL COMMENT '唯一编码，如 history.draws',
  `parent_code` varchar(64) DEFAULT NULL COMMENT '一级分组编码，一级菜单为空',
  `title` varchar(50) NOT NULL,
  `path` varchar(128) DEFAULT NULL COMMENT '页面路由；分组/占位菜单为空',
  `menu_type` varchar(16) NOT NULL DEFAULT 'item' COMMENT 'group / item',
  `sort_order` int NOT NULL DEFAULT 0,
  `status` tinyint NOT NULL DEFAULT 1 COMMENT '1 启用 0 隐藏',
  `mobile_visible` tinyint NOT NULL DEFAULT 1 COMMENT '手机端是否显示',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_code` (`code`),
  KEY `idx_parent` (`parent_code`,`sort_order`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='菜单/页面定义';

-- 4. 用户菜单授权（存在即授权；只存二级页面）
CREATE TABLE IF NOT EXISTS `conf_user_menu` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `user_id` bigint unsigned NOT NULL,
  `menu_code` varchar(64) NOT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `created_by` bigint unsigned DEFAULT NULL COMMENT '授权操作人',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_user_menu` (`user_id`,`menu_code`),
  KEY `idx_menu` (`menu_code`),
  CONSTRAINT `fk_um_user` FOREIGN KEY (`user_id`) REFERENCES `conf_user_account` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户-菜单授权';

-- 5. 菜单授权变更日志
CREATE TABLE IF NOT EXISTS `conf_user_menu_log` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `user_id` bigint unsigned NOT NULL COMMENT '被操作用户',
  `menu_code` varchar(64) NOT NULL,
  `action` varchar(16) NOT NULL COMMENT 'GRANT / REVOKE',
  `operator_id` bigint unsigned DEFAULT NULL COMMENT '操作人',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_user_time` (`user_id`,`created_at`),
  KEY `idx_operator_time` (`operator_id`,`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户菜单授权变更日志';

-- ============================================================
-- 第二部分：07 初始化菜单（按当前侧边栏）
-- ============================================================
INSERT INTO `conf_menu` (`code`,`parent_code`,`title`,`path`,`menu_type`,`sort_order`,`status`) VALUES
('group.overview',      NULL,                 '总览',         NULL,                     'group', 10, 1),
('dashboard.home',      'group.overview',     '首页看板',     '/',                      'item',  10, 1),

('group.history',       NULL,                 '历史数据',     NULL,                     'group', 20, 1),
('history.draws',       'group.history',      '开奖历史',     '/draws',                 'item',  10, 1),
('history.trend',       'group.history',      '走势图',       '/trend',                 'item',  20, 1),
('history.freq',        'group.history',      '频率统计',     '/stats',                 'item',  30, 1),
('history.omission',    'group.history',      '遗漏统计',     '/analysis',              'item',  40, 1),

('group.platform',      NULL,                 '平台预测',     NULL,                     'group', 30, 1),
('platform.extract',    'group.platform',     '生肖提取器',   '/platform/extract',      'item',  10, 1),
('platform.quality',    'group.platform',     '平台优劣',     '/platform/quality',      'item',  20, 1),
('platform.monthly',    'group.platform',     '平台预测',     '/platform/monthly',      'item',  30, 1),
('platform.rank',       'group.platform',     '历史比例',     '/platform/rank',         'item',  40, 1),

('group.admin',         NULL,                 '数据维护',     NULL,                     'group', 40, 1),
('admin.predictions',   'group.admin',        '预测数据（录入）', '/admin/predictions',   'item',  10, 1),
('admin.sync',          'group.admin',        '开奖数据（同步）', '/admin/sync',         'item',  30, 1),
('admin.settle',        'group.admin',        '命中结算',     NULL,                     'item',  40, 0),

('group.config',        NULL,                 '配置管理',     NULL,                     'group', 50, 1),
('config.users',        'group.config',       '用户管理',     '/config/users',          'item',  10, 1),
('config.permissions',  'group.config',       '权限配置',     '/config/permissions',    'item',  20, 1)
ON DUPLICATE KEY UPDATE
  `parent_code` = VALUES(`parent_code`),
  `title` = VALUES(`title`),
  `path` = VALUES(`path`),
  `menu_type` = VALUES(`menu_type`),
  `sort_order` = VALUES(`sort_order`),
  `status` = VALUES(`status`);

-- ============================================================
-- 第三部分：09 的字段/索引补齐
-- 旧库可能没有这些字段/索引；07 的新建表已包含它们。
-- 提前到这里，保证 07 后续的 mobile_visible UPDATE 在旧库也能执行。
-- ============================================================
-- 3.1 conf_user_session.device_type
SET @has_col := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'conf_user_session' AND COLUMN_NAME = 'device_type'
);
SET @sql := IF(@has_col = 0,
  'ALTER TABLE `conf_user_session` ADD COLUMN `device_type` varchar(16) NOT NULL DEFAULT ''desktop'' COMMENT ''desktop/mobile'' AFTER `user_agent`',
  'SET @noop = 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 3.2 conf_user_login_log.device_type
SET @has_col := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'conf_user_login_log' AND COLUMN_NAME = 'device_type'
);
SET @sql := IF(@has_col = 0,
  'ALTER TABLE `conf_user_login_log` ADD COLUMN `device_type` varchar(16) NULL COMMENT ''desktop/mobile'' AFTER `user_agent`',
  'SET @noop = 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 3.3 conf_menu.mobile_visible
SET @has_col := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'conf_menu' AND COLUMN_NAME = 'mobile_visible'
);
SET @sql := IF(@has_col = 0,
  'ALTER TABLE `conf_menu` ADD COLUMN `mobile_visible` tinyint NOT NULL DEFAULT 1 COMMENT ''手机端是否显示'' AFTER `status`',
  'SET @noop = 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 3.4 conf_user_session.idx_user_device_active（依赖 3.1 的 device_type）
SET @has_idx := (
  SELECT COUNT(*) FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'conf_user_session' AND INDEX_NAME = 'idx_user_device_active'
);
SET @sql := IF(@has_idx = 0,
  'ALTER TABLE `conf_user_session` ADD KEY `idx_user_device_active` (`user_id`, `device_type`, `revoked_at`)',
  'SET @noop = 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- ============================================================
-- 第四部分：07 手机端菜单开关 / 下线菜单 / 默认授权
-- ============================================================
-- 手机端菜单：默认全部显示；以下页面手机端不展示
-- 用户管理/权限配置写死为「电脑端 + 超级管理员」可见
UPDATE `conf_menu` SET `mobile_visible` = 0
WHERE `code` IN (
  'admin.predictions', 'platform.extract', 'admin.sync', 'platform.quality',
  'config.users', 'config.permissions'
);

-- 兼容旧库：移除已下线的「开奖录入」菜单及其授权（可重复执行）
DELETE FROM `conf_user_menu` WHERE `menu_code` = 'admin.draws';
DELETE FROM `conf_menu` WHERE `code` = 'admin.draws';

-- 初始化授权（按角色默认）：
--   super_admin：全部启用菜单（platform.view 除外，超级管理员走角色直通）
--   admin：除「用户管理 / 权限配置 / platform.view」外的全部启用菜单
--   user：总览 / 历史数据 / 平台预测（不含 platform.view）
-- 注意：platform.view 是 10 新增的菜单，按约定不默认授权。
INSERT IGNORE INTO `conf_user_menu` (`user_id`,`menu_code`,`created_by`)
SELECT u.`id`, m.`code`, NULL
FROM `conf_user_account` u
JOIN `conf_menu` m
  ON m.`menu_type` = 'item'
 AND m.`status` = 1
WHERE u.`deleted_at` IS NULL
  AND u.`role` IN ('admin', 'super_admin')
  AND m.`code` <> 'platform.view'
  AND (u.`role` = 'super_admin' OR m.`code` NOT IN ('config.users', 'config.permissions'));

INSERT IGNORE INTO `conf_user_menu` (`user_id`,`menu_code`,`created_by`)
SELECT u.`id`, m.`code`, NULL
FROM `conf_user_account` u
JOIN `conf_menu` m
  ON m.`menu_type` = 'item'
 AND m.`status` = 1
 AND m.`parent_code` IN ('group.overview', 'group.history', 'group.platform')
WHERE u.`deleted_at` IS NULL
  AND u.`role` = 'user'
  AND m.`code` <> 'platform.view';

-- ============================================================
-- 第五部分：08 预测记录唯一键去掉 source_sheet
-- 旧：draw_date + source_sheet + issue_number + platform_name + channel_name
-- 新：draw_date + issue_number + platform_name + channel_name
-- 执行前建议备份 prediction_record。
-- ============================================================
-- 5.1 检查新唯一键下的重复数据（正常应无结果）
SELECT draw_date, issue_number, platform_name, channel_name, COUNT(*) AS n,
       GROUP_CONCAT(id ORDER BY id) AS ids,
       GROUP_CONCAT(source_sheet ORDER BY id SEPARATOR ' | ') AS sheets
FROM prediction_record
GROUP BY draw_date, issue_number, platform_name, channel_name
HAVING COUNT(*) > 1;

-- 5.2 去重：每组保留 deleted_at IS NULL 优先、id 最大的一条
DROP TEMPORARY TABLE IF EXISTS tmp_uk_keep;
CREATE TEMPORARY TABLE tmp_uk_keep AS
SELECT id FROM (
  SELECT id,
         ROW_NUMBER() OVER (
           PARTITION BY draw_date, issue_number, platform_name, channel_name
           ORDER BY (deleted_at IS NULL) DESC, id DESC
         ) AS rn
  FROM prediction_record
) t
WHERE rn = 1;

DELETE r FROM prediction_record r
LEFT JOIN tmp_uk_keep k ON k.id = r.id
WHERE k.id IS NULL;

DROP TEMPORARY TABLE IF EXISTS tmp_uk_keep;

-- 5.3 替换唯一键（已经是新键则跳过；旧键/无键则先删后加）
SET @uk_cols := NULL;
SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) INTO @uk_cols
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'prediction_record' AND INDEX_NAME = 'uk_record';
SET @uk_ok := (@uk_cols = 'draw_date,issue_number,platform_name,channel_name');
SET @sql := IF(@uk_ok, 'SET @noop = 1',
  IF(@uk_cols IS NULL, 'SET @noop = 1',
    'ALTER TABLE `prediction_record` DROP INDEX `uk_record`'));
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @sql := IF(@uk_ok, 'SET @noop = 1',
  'ALTER TABLE `prediction_record` ADD UNIQUE KEY `uk_record` (`draw_date`, `issue_number`, `platform_name`, `channel_name`)');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 5.4 校验：应为 draw_date / issue_number / platform_name / channel_name
SHOW INDEX FROM prediction_record WHERE Key_name = 'uk_record';

-- ============================================================
-- 第六部分：09 会话清理 / 手机菜单 / 权限收紧
-- ============================================================
-- 6.1 清理同一账号、同一设备类型下的重复活跃会话
--     保留 1 个 desktop + 1 个 mobile，不影响另一类型
UPDATE conf_user_session s
JOIN (
  SELECT user_id, device_type, MAX(id) AS keep_id
    FROM conf_user_session
   WHERE revoked_at IS NULL
   GROUP BY user_id, device_type
) k ON k.user_id = s.user_id AND k.device_type = s.device_type
SET s.revoked_at = NOW(), s.revoke_reason = 'KICKED'
WHERE s.revoked_at IS NULL AND s.id <> k.keep_id;

-- 6.2 手机端菜单：先全部显示，再隐藏指定页面
UPDATE conf_menu SET mobile_visible = 1;
UPDATE conf_menu SET mobile_visible = 0
WHERE code IN (
  'admin.predictions',
  'platform.extract',
  'admin.sync',
  'platform.quality',
  'config.users',
  'config.permissions'
);

-- 6.3 用户管理/权限配置只属于超级管理员：移除其他角色的授权记录
DELETE um FROM conf_user_menu um
JOIN conf_user_account u ON u.id = um.user_id
WHERE um.menu_code IN ('config.users', 'config.permissions')
  AND u.role <> 'super_admin';

-- 6.4 校验
SHOW INDEX FROM conf_user_session WHERE Key_name = 'idx_user_device_active';
SELECT code, title, mobile_visible FROM conf_menu ORDER BY sort_order, code;

-- ============================================================
-- 第七部分：10 新增「预测查看」菜单（不默认授权）
-- ============================================================
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('platform.view', 'group.admin', '预测查看', '/platform/view', 'item', 5, 1, 1)
ON DUPLICATE KEY UPDATE
  `parent_code`    = VALUES(`parent_code`),
  `title`          = VALUES(`title`),
  `path`           = VALUES(`path`),
  `menu_type`      = VALUES(`menu_type`),
  `sort_order`     = VALUES(`sort_order`),
  `status`         = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);

-- 校验：granted_users 为 0 属于正常；非超级管理员需在「权限配置」手动勾选
SELECT m.`code`, m.`parent_code`, m.`title`, m.`path`, m.`sort_order`, m.`status`, m.`mobile_visible`,
       (SELECT COUNT(*) FROM `conf_user_menu` um WHERE um.`menu_code` = m.`code`) AS granted_users
FROM `conf_menu` m
WHERE m.`code` = 'platform.view';
