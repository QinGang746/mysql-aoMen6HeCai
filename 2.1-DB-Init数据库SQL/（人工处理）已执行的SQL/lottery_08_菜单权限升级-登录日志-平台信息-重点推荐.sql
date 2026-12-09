-- ==============================================================================
-- lottery_08：菜单权限升级（11~15 整合 + 重点推荐页面菜单）
-- 注意：本文件是 11~15 的整合升级版，不是历史「08-预测记录唯一键」脚本。
--
-- 适用：已经执行过 lottery_01 ~ 07（基础表、登录/菜单权限表）的库。
-- 用途：把 11~15 的增量脚本按依赖顺序整合成一个文件，便于升级上线。
--
-- 重要：
--   1) 本文件**不包含** 01~07 的建表/初始化数据，不要用于全新空库初始化。
--   2) 所有语句均幂等（菜单 ON DUPLICATE、索引/表 IF NOT EXISTS、授权 INSERT IGNORE），
--      可重复执行；但 13/14/15 的“补授权”段会为已有页面授权的用户补全对应权限。
--      如果目标库已经执行过这些脚本并做过精细授权调整，执行前请备份：
--      conf_menu / conf_user_menu / conf_user_menu_log / conf_user_session。
--   3) 当前 13 号 Tab 脚本只创建了 platform.focus.* 的 Tab，没有创建页面菜单本身；
--      本文件第 0 节会幂等补齐 platform.focus 页面菜单（已有则更新为代码约定值）。
--
-- 执行：
--   mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_08_菜单权限升级.sql"
-- ==============================================================================

SET NAMES utf8mb4;
USE lottery;

-- ============================================================
-- 0. 补齐「重点推荐」页面菜单（幂等）
--    code=platform.focus，挂在「数据维护 group.admin」下，排序 6，手机端可见
-- ============================================================
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('platform.focus', 'group.admin', '重点推荐', '/platform/focus', 'item', 6, 1, 1)
ON DUPLICATE KEY UPDATE
  `parent_code` = VALUES(`parent_code`),
  `title` = VALUES(`title`),
  `path` = VALUES(`path`),
  `menu_type` = VALUES(`menu_type`),
  `sort_order` = VALUES(`sort_order`),
  `status` = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);


-- ==============================================================================
-- 来源：lottery_11-登录检查菜单.sql
-- ==============================================================================

-- ============================================================
-- lottery_11：新增「配置管理 → 登录检查」菜单（幂等）
-- 适用：已执行 lottery_01 ~ 07 的库。
--
-- 说明：
--   1) 只新增菜单定义，不默认给管理员/普通用户授权；
--      超级管理员在 getGrantedCodes 里走角色直通，天然可见。
--   2) 管理员/普通用户如需查看，在「权限配置」里手动勾选。
--   3) 附带登录日志/会话的查询索引；已存在则自动跳过。
--
-- 执行：
--   mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_11-登录检查菜单.sql"
-- ============================================================

SET NAMES utf8mb4;
USE lottery;

-- 1. 菜单定义（配置管理 group.config 下，排在权限配置之后）
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('config.loginCheck', 'group.config', '登录检查', '/config/login-check', 'item', 30, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code` = VALUES(`parent_code`),
  `title` = VALUES(`title`),
  `path` = VALUES(`path`),
  `menu_type` = VALUES(`menu_type`),
  `sort_order` = VALUES(`sort_order`),
  `status` = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);

-- 2. 登录日志：按时间查询/排序
SET @sql = (
  SELECT IF(
    EXISTS(
      SELECT 1 FROM information_schema.STATISTICS
       WHERE TABLE_SCHEMA = DATABASE()
         AND TABLE_NAME = 'conf_user_login_log'
         AND INDEX_NAME = 'idx_created_at'
    ),
    'SELECT 1',
    'ALTER TABLE `conf_user_login_log` ADD KEY `idx_created_at` (`created_at`)'
  )
);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 3. 在线会话：按撤销状态/过期时间查询
SET @sql = (
  SELECT IF(
    EXISTS(
      SELECT 1 FROM information_schema.STATISTICS
       WHERE TABLE_SCHEMA = DATABASE()
         AND TABLE_NAME = 'conf_user_session'
         AND INDEX_NAME = 'idx_active'
    ),
    'SELECT 1',
    'ALTER TABLE `conf_user_session` ADD KEY `idx_active` (`revoked_at`, `expires_at`)'
  )
);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 4. 会话：按最近活跃时间查询空闲会话
SET @sql = (
  SELECT IF(
    EXISTS(
      SELECT 1 FROM information_schema.STATISTICS
       WHERE TABLE_SCHEMA = DATABASE()
         AND TABLE_NAME = 'conf_user_session'
         AND INDEX_NAME = 'idx_last_seen'
    ),
    'SELECT 1',
    'ALTER TABLE `conf_user_session` ADD KEY `idx_last_seen` (`last_seen_at`)'
  )
);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- ==============================================================================
-- 来源：lottery_12-平台信息菜单.sql
-- ==============================================================================

-- ============================================================
-- lottery_12：新增「配置管理 → 平台信息」菜单（幂等）
-- 适用：已执行 lottery_01 ~ 11 的库。
--
-- 说明：
--   1) 只新增菜单定义，不默认给管理员/普通用户授权；
--      超级管理员在 getGrantedCodes 里走角色直通，天然可见。
--   2) 新增平台信息修改审计表，记录改名同步影响的历史预测记录数。
--   3) 附带平台名称/栏目名称查询索引；已存在则自动跳过。
--
-- 执行：
--   mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_12-平台信息菜单.sql"
-- ============================================================

SET NAMES utf8mb4;
USE lottery;

-- 1. 菜单定义（配置管理 group.config 下，排在登录检查之后）
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('config.platforms', 'group.config', '平台信息', '/config/platforms', 'item', 40, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code` = VALUES(`parent_code`),
  `title` = VALUES(`title`),
  `path` = VALUES(`path`),
  `menu_type` = VALUES(`menu_type`),
  `sort_order` = VALUES(`sort_order`),
  `status` = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);

-- 2. 平台信息修改审计
CREATE TABLE IF NOT EXISTS `conf_platform_change_log` (
  `id`                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `platform_id`         BIGINT UNSIGNED NOT NULL COMMENT 'platform_info.id',
  `operator_id`         BIGINT UNSIGNED DEFAULT NULL COMMENT '操作人 conf_user_account.id',
  `operator_name`       VARCHAR(50)     DEFAULT NULL COMMENT '操作人登录名',
  `old_plat_type`       VARCHAR(20)     NOT NULL,
  `old_plat_name`       VARCHAR(100)    NOT NULL,
  `old_plat_predict_name` VARCHAR(100)  NOT NULL,
  `new_plat_type`       VARCHAR(20)     NOT NULL,
  `new_plat_name`       VARCHAR(100)    NOT NULL,
  `new_plat_predict_name` VARCHAR(100)  NOT NULL,
  `affected_predictions` INT UNSIGNED   NOT NULL DEFAULT 0 COMMENT '同步更新的历史预测记录数',
  `ip`                  VARCHAR(45)     DEFAULT NULL,
  `created_at`          DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_platform_time` (`platform_id`, `created_at`),
  KEY `idx_operator_time` (`operator_id`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='平台信息修改审计';

-- 3. platform_info：按平台名称 + 栏目名称查重
SET @sql = (
  SELECT IF(
    EXISTS(
      SELECT 1 FROM information_schema.STATISTICS
       WHERE TABLE_SCHEMA = DATABASE()
         AND TABLE_NAME = 'platform_info'
         AND INDEX_NAME = 'idx_plat_name_predict'
    ),
    'SELECT 1',
    'ALTER TABLE `platform_info` ADD KEY `idx_plat_name_predict` (`plat_name`, `plat_predict_name`)'
  )
);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 4. prediction_record：按平台名称 + 栏目名称查重（改名冲突检查）
SET @sql = (
  SELECT IF(
    EXISTS(
      SELECT 1 FROM information_schema.STATISTICS
       WHERE TABLE_SCHEMA = DATABASE()
         AND TABLE_NAME = 'prediction_record'
         AND INDEX_NAME = 'idx_platform_name_channel'
    ),
    'SELECT 1',
    'ALTER TABLE `prediction_record` ADD KEY `idx_platform_name_channel` (`platform_name`, `channel_name`)'
  )
);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- ==============================================================================
-- 来源：lottery_13-预测查看改名开发中.sql
-- ==============================================================================

-- ============================================================
-- lottery_13：菜单「数据维护 → 预测查看」改名为「开发中ing」（幂等）
-- 说明：原右侧内容已整体移入「重点推荐 → 预测查看」tab；本菜单（code 仍为 platform.view，
--       路径仍为 /platform/view，已有授权不变）右侧留空，供后续二次开发。
-- 只改 conf_menu.title，不新增菜单、不改授权。
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

UPDATE `conf_menu` SET `title` = '开发中ing' WHERE `code` = 'platform.view';

-- ==============================================================================
-- 来源：lottery_13-重点推荐页内Tab权限.sql
-- ==============================================================================

-- ============================================================
-- lottery_13：重点推荐页内 Tab 权限（幂等）
--
-- 说明：
--   1) 给「重点推荐」页面增加 3 个页内 Tab 权限：
--        platform.focus.view   预测查看
--        platform.focus.stats  特码统计
--        platform.focus.ride   是否上车
--   2) tab 仍存 conf_menu（menu_type='tab'），授权仍存 conf_user_menu。
--   3) 已有 platform.focus 页面授权的用户，默认补全 3 个 tab；
--      已有 tab 授权的用户，补全页面授权。
--
-- 执行：
--   mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_13-重点推荐页内Tab权限.sql"
-- ============================================================

SET NAMES utf8mb4;
USE lottery;

-- 1. 页内 Tab 定义
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('platform.focus.view',  'platform.focus', '预测查看', NULL, 'tab', 10, 1, 0),
  ('platform.focus.stats', 'platform.focus', '特码统计', NULL, 'tab', 20, 1, 0),
  ('platform.focus.ride',  'platform.focus', '是否上车', NULL, 'tab', 30, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code` = VALUES(`parent_code`),
  `title` = VALUES(`title`),
  `path` = VALUES(`path`),
  `menu_type` = VALUES(`menu_type`),
  `sort_order` = VALUES(`sort_order`),
  `status` = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);

-- 2. 已有页面授权的用户：默认补全该页面下全部 tab
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.`user_id`, t.`code`, NULL
FROM `conf_user_menu` um
JOIN `conf_menu` t
  ON t.`parent_code` = um.`menu_code`
 AND t.`menu_type` = 'tab'
 AND t.`status` = 1
WHERE um.`menu_code` = 'platform.focus';

-- 3. 已有 tab 授权的用户：补全其父页面授权
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.`user_id`, t.`parent_code`, NULL
FROM `conf_user_menu` um
JOIN `conf_menu` t
  ON t.`code` = um.`menu_code`
 AND t.`menu_type` = 'tab'
 AND t.`status` = 1
WHERE t.`parent_code` IS NOT NULL;

-- ==============================================================================
-- 来源：lottery_14-预测数据操作权限.sql
-- ==============================================================================

-- ============================================================
-- lottery_14：预测数据操作权限（幂等）
--
-- 说明：
--   1) 给「预测数据（录入）」页面增加单个操作权限：
--        admin.predictions.edit  Excel 导入 / 新增 / 编辑 / 删除
--      页面查看权限仍是 admin.predictions。
--   2) 操作权限存 conf_menu（menu_type='action'），授权仍存 conf_user_menu。
--   3) 已有 admin.predictions 页面授权的用户，默认补全操作权限；
--      已有操作权限的用户，补全页面授权。
--
-- 执行：
--   mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_14-预测数据操作权限.sql"
-- ============================================================

SET NAMES utf8mb4;
USE lottery;

-- 1. 操作权限定义
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('admin.predictions.edit', 'admin.predictions', '预测数据维护（Excel导入/新增/编辑/删除）', NULL, 'action', 10, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code` = VALUES(`parent_code`),
  `title` = VALUES(`title`),
  `path` = VALUES(`path`),
  `menu_type` = VALUES(`menu_type`),
  `sort_order` = VALUES(`sort_order`),
  `status` = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);

-- 2. 已有页面授权的用户：默认补全该页面的操作权限
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.`user_id`, t.`code`, NULL
FROM `conf_user_menu` um
JOIN `conf_menu` t
  ON t.`parent_code` = um.`menu_code`
 AND t.`menu_type` = 'action'
 AND t.`status` = 1
WHERE um.`menu_code` = 'admin.predictions';

-- 3. 已有操作权限的用户：补全其父页面授权
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.`user_id`, t.`parent_code`, NULL
FROM `conf_user_menu` um
JOIN `conf_menu` t
  ON t.`code` = um.`menu_code`
 AND t.`menu_type` = 'action'
 AND t.`status` = 1
WHERE t.`parent_code` IS NOT NULL;

-- ==============================================================================
-- 来源：lottery_15-拆分预测数据导入权限.sql
-- ==============================================================================

-- ============================================================
-- lottery_15：拆分预测数据「Excel 导入」和「增删改」操作权限（幂等）
--
-- 说明：
--   admin.predictions.import  Excel 导入
--   admin.predictions.edit    新增 / 编辑 / 删除（不含 Excel 导入）
--   两者仍存 conf_menu（menu_type='action'），授权存 conf_user_menu。
--   已有 admin.predictions 页面授权的用户，默认补全 Excel 导入权限；
--   已有的 edit 授权保持不变（不重新授予已取消的权限）。
--
-- 执行：
--   mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_15-拆分预测数据导入权限.sql"
-- ============================================================

SET NAMES utf8mb4;
USE lottery;

-- 1. 两个操作权限定义（edit 已存在时更新标题/排序，import 新增）
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('admin.predictions.import', 'admin.predictions', 'Excel 导入', NULL, 'action', 10, 1, 0),
  ('admin.predictions.edit',   'admin.predictions', '预测数据维护（新增/编辑/删除）', NULL, 'action', 20, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code` = VALUES(`parent_code`),
  `title` = VALUES(`title`),
  `path` = VALUES(`path`),
  `menu_type` = VALUES(`menu_type`),
  `sort_order` = VALUES(`sort_order`),
  `status` = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);

-- 2. 已有页面授权的用户：默认补全 Excel 导入权限
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.`user_id`, 'admin.predictions.import', NULL
FROM `conf_user_menu` um
JOIN `conf_menu` t
  ON t.`code` = 'admin.predictions.import'
 AND t.`status` = 1
WHERE um.`menu_code` = 'admin.predictions';

-- 3. 已有 Excel 导入权限的用户：补全父页面授权
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.`user_id`, 'admin.predictions', NULL
FROM `conf_user_menu` um
JOIN `conf_menu` t
  ON t.`code` = 'admin.predictions.import'
 AND t.`status` = 1
WHERE um.`menu_code` = 'admin.predictions.import';

-- ==============================================================================
-- 验证（只读）
-- ==============================================================================
-- 1) 菜单/权限定义
SELECT `code`, `parent_code`, `title`, `path`, `menu_type`, `sort_order`, `status`, `mobile_visible`
FROM `conf_menu`
WHERE `code` IN (
  'config.loginCheck', 'config.platforms',
  'platform.focus', 'platform.focus.view', 'platform.focus.stats', 'platform.focus.ride',
  'admin.predictions.import', 'admin.predictions.edit'
)
ORDER BY `parent_code`, `sort_order`, `code`;

-- 2) 授权数量
SELECT `menu_code`, COUNT(*) AS `user_count`
FROM `conf_user_menu`
WHERE `menu_code` IN (
  'config.loginCheck', 'config.platforms',
  'platform.focus.view', 'platform.focus.stats', 'platform.focus.ride',
  'admin.predictions.import', 'admin.predictions.edit'
)
GROUP BY `menu_code`
ORDER BY `menu_code`;

-- 3) 平台信息修改审计表应存在
SELECT COUNT(*) AS `conf_platform_change_log_行数` FROM `conf_platform_change_log`;
