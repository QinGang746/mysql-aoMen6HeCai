-- =============================================================================
-- lottery_24 预测录入检查（系统管理 → 预测录入检查）
--   1) 菜单：页面 + 3 个 Tab + 4 个操作权限（system 域，仅超管/系统授权可见）
--   2) conf_entry_check_type：预测类型 → 栏目接口 tags 参数 / 解析器 / 期望个数
--      先只给 9 肖 配 tags=74，其余类型留空，后续拓展 8 肖/波色/大小时补 tag 即可
--   3) conf_entry_check_stage：预览暂存（batch_no 维度，2 小时过期）
--   4) conf_fetch_task.trigger_type 增加 entrycheck，供「执行记录」Tab 过滤
-- 幂等：可重复执行
-- =============================================================================
SET NAMES utf8mb4;
USE lottery;

-- ---------- 1. 菜单 ----------
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `menu_scope`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('system.entryCheck',         'group.system',       '预测录入检查', '/system/entry-check', 'item',   'system', 30, 1, 0),
  ('system.entryCheck.fetch',   'system.entryCheck',  '采集录入',     NULL,                  'tab',    'system', 10, 1, 0),
  ('system.entryCheck.check',   'system.entryCheck',  '差异检查',     NULL,                  'tab',    'system', 20, 1, 0),
  ('system.entryCheck.logs',    'system.entryCheck',  '执行记录',     NULL,                  'tab',    'system', 30, 1, 0),
  ('system.entryCheck.execute', 'system.entryCheck',  '执行采集',     NULL,                  'action', 'system', 10, 1, 0),
  ('system.entryCheck.apply',   'system.entryCheck',  '确认写库',     NULL,                  'action', 'system', 20, 1, 0),
  ('system.entryCheck.force',   'system.entryCheck',  '强制覆盖',     NULL,                  'action', 'system', 30, 1, 0),
  ('system.entryCheck.export',  'system.entryCheck',  '导出结果',     NULL,                  'action', 'system', 90, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code`=VALUES(`parent_code`), `title`=VALUES(`title`), `path`=VALUES(`path`),
  `menu_type`=VALUES(`menu_type`), `menu_scope`=VALUES(`menu_scope`),
  `sort_order`=VALUES(`sort_order`), `status`=VALUES(`status`), `mobile_visible`=VALUES(`mobile_visible`);

-- ---------- 2. 类型配置 ----------
CREATE TABLE IF NOT EXISTS `conf_entry_check_type` (
  `predict_type` varchar(10) NOT NULL COMMENT '预测类型：9肖/8肖/7肖/6肖/4肖/2肖/波色/大小/单双/家野',
  `tag_id` int unsigned DEFAULT NULL COMMENT '栏目接口 /categorys/forum/{year}/cursor?tags= 的值；NULL=待配置',
  `expect_count` tinyint unsigned NOT NULL DEFAULT '0' COMMENT '生肖类期望个数；非生肖类为 0',
  `parser` varchar(20) NOT NULL DEFAULT 'zodiac' COMMENT '解析器：zodiac/color/size/parity/jiaYe',
  `enabled` tinyint NOT NULL DEFAULT '1' COMMENT '1 启用 0 停用',
  `remark` varchar(200) DEFAULT NULL,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`predict_type`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='预测录入检查-类型配置';

INSERT INTO `conf_entry_check_type` (`predict_type`, `tag_id`, `expect_count`, `parser`, `enabled`, `remark`) VALUES
  ('9肖', 74,   9, 'zodiac',  1, '17图库 9 肖，tags=74'),
  ('8肖', 73,   8, 'zodiac',  1, 'tags=73'),
  ('7肖', 72,   7, 'zodiac',  1, 'tags=72'),
  ('6肖', 71,   6, 'zodiac',  1, 'tags=71'),
  ('4肖', 16,   4, 'zodiac',  1, 'tags=16'),
  ('2肖', NULL, 2, 'zodiac',  1, '待配置 tags'),
  ('波色', 48,  0, 'color',  1, 'tags=48；预测内容如 蓝波、绿波'),
  ('大小', 50,  0, 'size',   1, 'tags=50'),
  ('单双', NULL, 0, 'parity', 1, '待配置 tags'),
  ('家野', 51,  0, 'jiaYe',  1, 'tags=51')
ON DUPLICATE KEY UPDATE
  `tag_id`=VALUES(`tag_id`), `expect_count`=VALUES(`expect_count`),
  `parser`=VALUES(`parser`), `enabled`=VALUES(`enabled`), `remark`=VALUES(`remark`);

-- ---------- 3. 预览暂存 ----------
CREATE TABLE IF NOT EXISTS `conf_entry_check_stage` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `batch_no` varchar(40) NOT NULL COMMENT '预览批次号',
  `predict_type` varchar(10) NOT NULL,
  `platform_id` bigint unsigned DEFAULT NULL,
  `platform_name` varchar(100) NOT NULL,
  `channel_name` varchar(200) NOT NULL,
  `channel_url_name` varchar(200) DEFAULT NULL,
  `source_sheet` varchar(40) NOT NULL,
  `post_id` bigint unsigned NOT NULL,
  `draw_year` smallint unsigned NOT NULL,
  `draw_no` int unsigned NOT NULL,
  `prediction_content` varchar(255) NOT NULL,
  `killed_content` varchar(255) DEFAULT NULL,
  `db_status` enum('new','same','diff','pending') NOT NULL COMMENT 'new=新增 same=一致 diff=不同 pending=开奖未入库',
  `db_content` varchar(255) DEFAULT NULL COMMENT 'diff 时库内旧内容',
  `draw_date` date DEFAULT NULL,
  `hit_result` enum('命中','未命中','待开奖') NOT NULL DEFAULT '待开奖',
  `url_target` varchar(500) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `expires_at` datetime NOT NULL,
  `applied_at` datetime DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_batch` (`batch_no`, `db_status`, `applied_at`),
  KEY `idx_expires` (`expires_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='预测录入检查-预览暂存';

-- 已有库升级：差异检查只查未处理行，把批次索引扩展到 applied_at
ALTER TABLE `conf_entry_check_stage`
  DROP INDEX `idx_batch`,
  ADD INDEX `idx_batch` (`batch_no`, `db_status`, `applied_at`);

-- ---------- 4. 任务类型 ----------
ALTER TABLE `conf_fetch_task`
  MODIFY COLUMN `trigger_type` enum('manual','cron','retry','entrycheck') NOT NULL DEFAULT 'manual';
