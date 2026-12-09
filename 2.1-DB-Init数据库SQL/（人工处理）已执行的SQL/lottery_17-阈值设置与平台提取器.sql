-- =============================================================================
-- lottery_17 阈值设置与平台提取器（需求 17）
-- 整合原 lottery_23-阈值设置-明灯规则组.sql + lottery_24-预测录入检查菜单与暂存表.sql
-- （菜单名已改为「平台提取器」，原文件归档在 历史被整合的SQL-临时可删）
--
-- 内容：
--   1) 阈值设置新增「反向明灯」规则组：conf_insight_rule_sys.contrarian.minN（默认 30）
--   2) 平台提取器（系统管理 → 平台提取器）：
--      - 菜单：页面 + 3 个 Tab + 4 个操作权限（system 域，仅超管/系统授权可见）
--      - conf_entry_check_source：数据源（平台地址 / 栏目接口路径 / 参数名 / 响应类型）
--      - conf_entry_check_type：预测类型（source_key + predict_type 联合主键）
--      - conf_entry_check_stage：预览暂存（batch_no 维度，2 小时过期）
--      - conf_fetch_task.trigger_type 增加 entrycheck，供「执行记录」Tab 过滤
--
-- 幂等：可重复执行
-- 回滚：
--   DELETE FROM conf_insight_rule_sys WHERE rule_key='contrarian.minN';
--   DELETE FROM conf_menu WHERE code LIKE 'system.entryCheck%';
--   DROP TABLE IF EXISTS conf_entry_check_stage;
--   DROP TABLE IF EXISTS conf_entry_check_type;
--   DROP TABLE IF EXISTS conf_entry_check_source;
--   ALTER TABLE conf_fetch_task
--     MODIFY COLUMN trigger_type enum('manual','cron','retry') NOT NULL DEFAULT 'manual';
-- =============================================================================
SET NAMES utf8mb4;
USE lottery;

-- -----------------------------------------------------------------------------
-- 1. 阈值设置：新增「反向明灯」规则组（原 lottery_23）
--    明灯（平台评测）样本门槛从硬编码 30 条改为可配置规则。
-- -----------------------------------------------------------------------------
-- rule_group 是枚举，原库只有 7 组；先补 contrarian，否则 INSERT 会报 Data truncated
ALTER TABLE `conf_insight_rule_sys`
  MODIFY COLUMN `rule_group`
  enum('omission','streak','consensus','turning','compound','calendar','backtest','contrarian') NOT NULL;

INSERT INTO conf_insight_rule_sys (rule_key, rule_group, category, label, threshold, enabled, sort_order)
SELECT 'contrarian.minN', 'contrarian', NULL, '明灯样本门槛（已结算条数≥该值才下强结论）', 30, 1, 70
  FROM DUAL
 WHERE NOT EXISTS (SELECT 1 FROM conf_insight_rule_sys WHERE rule_key = 'contrarian.minN');

-- -----------------------------------------------------------------------------
-- 2. 平台提取器（原 lottery_24）
-- -----------------------------------------------------------------------------

-- ---------- 2.1 菜单 ----------
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `menu_scope`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('system.entryCheck',         'group.system',       '平台提取器', '/system/entry-check', 'item',   'system', 30, 1, 0),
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

-- ---------- 2.2 数据源配置 ----------
-- 平台连接信息从代码挪到数据：换平台只改这张表，不改代码。
-- category_path / detail_path 支持模板变量：{year} {tag} {perPage} {cursor} {page} {postId}
CREATE TABLE IF NOT EXISTS `conf_entry_check_source` (
  `source_key` varchar(40) NOT NULL COMMENT '数据源标识，如 17tuku',
  `name` varchar(100) NOT NULL COMMENT '显示名称',
  `api_base` varchar(255) NOT NULL COMMENT '接口根地址',
  `category_path` varchar(500) NOT NULL COMMENT '栏目接口路径模板：{year}/{tag}/{perPage}/{cursor}',
  `detail_path` varchar(500) NOT NULL COMMENT '详情接口路径模板：{postId}',
  `web_url_template` varchar(500) NOT NULL DEFAULT '/#/users/{userId}/forums/{postId}' COMMENT '帖子网页地址模板：{userId}/{postId}',
  `tag_param` varchar(40) NOT NULL DEFAULT 'tags' COMMENT '栏目参数名',
  `per_page_param` varchar(40) NOT NULL DEFAULT 'per_page' COMMENT '每页条数参数名',
  `cursor_param` varchar(40) NOT NULL DEFAULT 'cursor' COMMENT '游标参数名（cursor_json 用）',
  `page_param` varchar(40) NOT NULL DEFAULT 'page' COMMENT '页码参数名（page_json 用）',
  `response_type` varchar(20) NOT NULL DEFAULT 'cursor_json' COMMENT '响应类型：cursor_json / page_json',
  `enabled` tinyint NOT NULL DEFAULT '1' COMMENT '1 启用 0 停用',
  `remark` varchar(200) DEFAULT NULL,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`source_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='平台提取器-数据源配置';

-- 已有库升级：老版本 source 表没有 web_url_template，补上
SET @has_web := (SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'conf_entry_check_source' AND COLUMN_NAME = 'web_url_template');
SET @ddl2 := IF(@has_web = 0,
  'ALTER TABLE `conf_entry_check_source` ADD COLUMN `web_url_template` varchar(500) NOT NULL DEFAULT ''/#/users/{userId}/forums/{postId}'' COMMENT ''帖子网页地址模板：{userId}/{postId}'' AFTER `detail_path`',
  'SELECT 1');
PREPARE st2 FROM @ddl2; EXECUTE st2; DEALLOCATE PREPARE st2;

INSERT INTO `conf_entry_check_source`
  (`source_key`, `name`, `api_base`, `category_path`, `detail_path`,
   `web_url_template`, `tag_param`, `per_page_param`, `cursor_param`, `page_param`, `response_type`, `enabled`, `remark`)
VALUES
  ('17tuku', '17图库', 'https://ypbgeg.o3h1q-wbdqu-onpvfc.work:21033',
   '/api/v1/forums/categorys/forum/{year}/cursor',
   '/api/v1/forums/{postId}',
   '/#/users/{userId}/forums/{postId}',
   'tags', 'per_page', 'cursor', 'page', 'cursor_json', 1, '栏目接口 + 帖子详情')
ON DUPLICATE KEY UPDATE
  `name`=VALUES(`name`), `api_base`=VALUES(`api_base`),
  `category_path`=VALUES(`category_path`), `detail_path`=VALUES(`detail_path`),
  `web_url_template`=VALUES(`web_url_template`),
  `tag_param`=VALUES(`tag_param`), `per_page_param`=VALUES(`per_page_param`),
  `cursor_param`=VALUES(`cursor_param`), `page_param`=VALUES(`page_param`),
  `response_type`=VALUES(`response_type`), `enabled`=VALUES(`enabled`), `remark`=VALUES(`remark`);

-- ---------- 2.3 类型配置 ----------
CREATE TABLE IF NOT EXISTS `conf_entry_check_type` (
  `source_key` varchar(40) NOT NULL DEFAULT '17tuku' COMMENT '数据源标识，对应 conf_entry_check_source.source_key',
  `predict_type` varchar(10) NOT NULL COMMENT '预测类型：9肖/8肖/7肖/6肖/4肖/2肖/波色/大小/单双/家野',
  `tag_id` int unsigned DEFAULT NULL COMMENT '栏目接口 /categorys/forum/{year}/cursor?tags= 的值；NULL=待配置',
  `expect_count` tinyint unsigned NOT NULL DEFAULT '0' COMMENT '生肖类期望个数；非生肖类为 0',
  `parser` varchar(20) NOT NULL DEFAULT 'zodiac' COMMENT '解析器：zodiac/color/size/parity/jiaYe',
  `enabled` tinyint NOT NULL DEFAULT '1' COMMENT '1 启用 0 停用',
  `remark` varchar(200) DEFAULT NULL,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`source_key`, `predict_type`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='平台提取器-类型配置';

-- 已有库升级：补 source_key 列，并把主键改成 (source_key, predict_type)
SET @has_col := (SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'conf_entry_check_type' AND COLUMN_NAME = 'source_key');
SET @ddl := IF(@has_col = 0,
  'ALTER TABLE `conf_entry_check_type` ADD COLUMN `source_key` varchar(40) NOT NULL DEFAULT ''17tuku'' COMMENT ''数据源标识'' FIRST',
  'SELECT 1');
PREPARE st FROM @ddl; EXECUTE st; DEALLOCATE PREPARE st;

ALTER TABLE `conf_entry_check_type`
  DROP PRIMARY KEY,
  ADD PRIMARY KEY (`source_key`, `predict_type`);

INSERT INTO `conf_entry_check_type`
  (`source_key`, `predict_type`, `tag_id`, `expect_count`, `parser`, `enabled`, `remark`) VALUES
  ('17tuku', '9肖', 74,   9, 'zodiac',  1, '17图库 9 肖，tags=74'),
  ('17tuku', '8肖', 73,   8, 'zodiac',  1, 'tags=73'),
  ('17tuku', '7肖', 72,   7, 'zodiac',  1, 'tags=72'),
  ('17tuku', '6肖', 71,   6, 'zodiac',  1, 'tags=71'),
  ('17tuku', '4肖', 16,   4, 'zodiac',  1, 'tags=16'),
  ('17tuku', '2肖', NULL, 2, 'zodiac',  1, '待配置 tags'),
  ('17tuku', '波色', 48,  0, 'color',  1, 'tags=48；预测内容如 蓝波、绿波'),
  ('17tuku', '大小', 50,  0, 'size',   1, 'tags=50'),
  ('17tuku', '单双', NULL, 0, 'parity', 1, '待配置 tags'),
  ('17tuku', '家野', 51,  0, 'jiaYe',  1, 'tags=51')
ON DUPLICATE KEY UPDATE
  `tag_id`=VALUES(`tag_id`), `expect_count`=VALUES(`expect_count`),
  `parser`=VALUES(`parser`), `enabled`=VALUES(`enabled`), `remark`=VALUES(`remark`);

-- ---------- 2.4 预览暂存 ----------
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
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='平台提取器-预览暂存';

-- 已有库升级：差异检查只查未处理行，把批次索引扩展到 applied_at
ALTER TABLE `conf_entry_check_stage`
  DROP INDEX `idx_batch`,
  ADD INDEX `idx_batch` (`batch_no`, `db_status`, `applied_at`);

-- ---------- 2.5 任务类型 ----------
ALTER TABLE `conf_fetch_task`
  MODIFY COLUMN `trigger_type` enum('manual','cron','retry','entrycheck') NOT NULL DEFAULT 'manual';

-- -----------------------------------------------------------------------------
-- 验证
-- -----------------------------------------------------------------------------
SELECT rule_key, rule_group, label, threshold, enabled
  FROM conf_insight_rule_sys WHERE rule_group = 'contrarian';

SELECT code, title, menu_type, menu_scope
  FROM conf_menu WHERE code LIKE 'system.entryCheck%' ORDER BY id;

SELECT source_key, name, api_base, category_path, detail_path, response_type, enabled
  FROM conf_entry_check_source ORDER BY source_key;

SELECT source_key, predict_type, tag_id, expect_count, parser, enabled
  FROM conf_entry_check_type
 ORDER BY source_key, FIELD(predict_type, '9肖','8肖','7肖','6肖','4肖','2肖','波色','大小','单双','家野');
