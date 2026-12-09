-- ==============================================================================
-- lottery_19 自动采集·全量整合（整合 lottery_16 建表与菜单 + lottery_17 接口字段 + lottery_18 标签字段）
-- 前置：lottery 库已按 lottery_01 建好，conf_menu 已有 group.system（lottery_10）
-- 幂等：建表 IF NOT EXISTS；菜单/设置 ON DUPLICATE KEY UPDATE；加列 information_schema 条件判断；可重复执行
-- 说明：本文件为 16/17/18 的整合版；原 16/17/18 文件保留，归档/删除由人工操作。
-- ==============================================================================
SET NAMES utf8mb4;
USE lottery;

-- ------------------------------------------------------------------------------
-- 第一部分（原 lottery_16）：采集数据源 / 任务 / 明细 / 挂起区 + 菜单 + 调度设置
-- ------------------------------------------------------------------------------

-- 1. 采集数据源（一个平台栏目 = 一行；历史表，代码现直接读 platform_info，可忽略）
CREATE TABLE IF NOT EXISTS conf_predict_source (
  id              BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  source_type     VARCHAR(20)      NOT NULL DEFAULT 'forum_api' COMMENT '数据源类型：forum_api',
  platform_id     BIGINT UNSIGNED  NULL COMMENT '关联 platform_info.id',
  platform_name   VARCHAR(100)    NOT NULL COMMENT '平台名，如 17图库',
  channel_name    VARCHAR(200)    NOT NULL COMMENT '栏目名，如 无双棒球',
  channel_url_name VARCHAR(200)   NULL COMMENT '渠道路径，如 高手论讨->无双棒球',
  base_url        VARCHAR(300)    NOT NULL COMMENT '站点根地址，如 https://mholmab...:21011',
  user_id         BIGINT UNSIGNED NOT NULL COMMENT '站点 user id（从 plat_web_url 提取）',
  content_label   VARCHAR(100)    NULL COMMENT '正文/栏目名匹配词，如 四肖中特；同用户多栏目时用于选帖',
  predict_type    ENUM('9肖','8肖','7肖','6肖','4肖','2肖','大小','单双','家野','波色') NOT NULL COMMENT '预测类型，同时是解析期望数量',
  source_sheet    VARCHAR(40)     NOT NULL COMMENT '来源 sheet，如 9肖-精选版',
  per_page        INT UNSIGNED    NOT NULL DEFAULT 100 COMMENT '单次拉取条数（回填可用 5000）',
  enabled         TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '1启用 0停用',
  last_fetch_at   DATETIME        NULL COMMENT '上次成功采集时间',
  last_draw       INT UNSIGNED    NULL COMMENT '上次采到的最新期号',
  remark          VARCHAR(255)    NULL,
  created_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_source (base_url(60), user_id),
  KEY idx_enabled (enabled),
  KEY idx_platform (platform_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='自动采集数据源';

-- 2. 采集任务
CREATE TABLE IF NOT EXISTS conf_fetch_task (
  id              BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  task_no         VARCHAR(40)      NOT NULL COMMENT '任务号，写入 prediction_record.import_batch',
  trigger_type    ENUM('manual','cron','retry') NOT NULL DEFAULT 'manual',
  target_draw     VARCHAR(10)     NULL COMMENT '目标期号（latest 模式为空）',
  status          ENUM('running','success','partial','failed') NOT NULL DEFAULT 'running',
  source_total    INT UNSIGNED    NOT NULL DEFAULT 0 COMMENT '执行的数据源数',
  inserted        INT UNSIGNED    NOT NULL DEFAULT 0 COMMENT '新插入条数',
  updated         INT UNSIGNED    NOT NULL DEFAULT 0 COMMENT '更新条数',
  skipped         INT UNSIGNED    NOT NULL DEFAULT 0 COMMENT '未变条数',
  pending         INT UNSIGNED    NOT NULL DEFAULT 0 COMMENT '挂起条数（等 draw_history）',
  failed          INT UNSIGNED    NOT NULL DEFAULT 0 COMMENT '失败数据源数',
  settled         INT UNSIGNED    NOT NULL DEFAULT 0 COMMENT '本轮结算的历史待开奖条数',
  operator_id     BIGINT UNSIGNED NULL,
  message         VARCHAR(500)    NULL,
  started_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  finished_at     DATETIME        NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uk_task_no (task_no),
  KEY idx_started (started_at),
  KEY idx_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='采集任务';

-- 3. 采集明细（每个数据源每次执行一行）
CREATE TABLE IF NOT EXISTS conf_fetch_log (
  id              BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  task_id         BIGINT UNSIGNED  NOT NULL,
  source_id       BIGINT UNSIGNED  NOT NULL,
  platform_name   VARCHAR(100)    NOT NULL,
  channel_name    VARCHAR(200)    NOT NULL,
  user_id         BIGINT UNSIGNED NOT NULL,
  http_status     SMALLINT UNSIGNED NULL COMMENT '0=网络错误',
  fetched_count   INT UNSIGNED    NOT NULL DEFAULT 0 COMMENT '接口返回条数',
  parsed_count    INT UNSIGNED    NOT NULL DEFAULT 0 COMMENT '解析成功条数',
  inserted        INT UNSIGNED    NOT NULL DEFAULT 0,
  updated         INT UNSIGNED    NOT NULL DEFAULT 0,
  skipped         INT UNSIGNED    NOT NULL DEFAULT 0,
  pending         INT UNSIGNED    NOT NULL DEFAULT 0 COMMENT '挂起（等开奖数据）',
  error           VARCHAR(500)    NULL COMMENT '失败原因',
  content_sample  VARCHAR(300)    NULL COMMENT '解析失败时的正文首行截断',
  duration_ms     INT UNSIGNED    NULL,
  created_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_task (task_id),
  KEY idx_source (source_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='采集明细日志';

-- 4. 挂起区：解析成功但 draw_history 还没有该期，等开奖数据补齐后落库
CREATE TABLE IF NOT EXISTS conf_fetch_pending (
  id              BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  source_id       BIGINT UNSIGNED  NOT NULL,
  platform_id     BIGINT UNSIGNED  NULL,
  platform_name   VARCHAR(100)    NOT NULL,
  channel_name    VARCHAR(200)    NOT NULL,
  channel_url_name VARCHAR(200)   NULL,
  source_sheet    VARCHAR(40)     NOT NULL,
  predict_type    ENUM('9肖','8肖','7肖','6肖','4肖','2肖','大小','单双','家野','波色') NOT NULL,
  post_id         BIGINT UNSIGNED NOT NULL COMMENT '站点帖子 id',
  draw_year       SMALLINT UNSIGNED NOT NULL COMMENT '帖子 year 字段',
  draw_no         INT UNSIGNED    NOT NULL COMMENT '正文解析出的期号',
  prediction_content VARCHAR(255) NOT NULL,
  killed_content  VARCHAR(255)    NOT NULL,
  url_display     VARCHAR(500)    NULL,
  url_target      VARCHAR(500)    NULL,
  first_seen_at   DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
  flushed_at      DATETIME        NULL COMMENT '落库时间',
  PRIMARY KEY (id),
  UNIQUE KEY uk_pending (platform_name(60), channel_name(60), draw_year, draw_no),
  KEY idx_flush (flushed_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='采集挂起区（等开奖数据）';

-- 5. 菜单：系统管理 → 自动采集
INSERT INTO conf_menu (code,parent_code,title,path,menu_type,menu_scope,sort_order,status,mobile_visible) VALUES
('system.autofetch','group.system','自动采集','/system/autofetch','item','system',20,1,0),
('system.autofetch.monitor','system.autofetch','采集监控',NULL,'tab','system',10,1,0),
('system.autofetch.sources','system.autofetch','数据源',NULL,'tab','system',20,1,0),
('system.autofetch.logs','system.autofetch','任务日志',NULL,'tab','system',30,1,0),
('system.autofetch.execute','system.autofetch','执行采集',NULL,'action','system',10,1,0),
('system.autofetch.retry','system.autofetch','重试',NULL,'action','system',20,1,0),
('system.autofetch.config','system.autofetch','数据源配置',NULL,'action','system',30,1,0)
ON DUPLICATE KEY UPDATE title=VALUES(title),path=VALUES(path),menu_type=VALUES(menu_type),
  menu_scope=VALUES(menu_scope),sort_order=VALUES(sort_order),status=VALUES(status);

-- 定时调度设置（默认关闭；开启：autofetch_enabled='1' + .env AUTOFETCH_CRON=1）
INSERT INTO conf_system_setting (setting_key, setting_value) VALUES
('autofetch_enabled','0'),('autofetch_times','22:40,12:30')
ON DUPLICATE KEY UPDATE setting_key=setting_key;

-- ------------------------------------------------------------------------------
-- 第二部分（原 lottery_17）：platform_info 接口采集字段（api_url 已废弃但保留列兼容）
-- ------------------------------------------------------------------------------

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_url');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_url VARCHAR(300) NULL COMMENT ''采集地址(已废弃,统一用plat_web_url)'' AFTER plat_web_url', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_enabled');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_enabled TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT ''1启用接口采集'' AFTER api_url', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_method');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_method VARCHAR(20) NULL COMMENT ''forum_api/topic_html'' AFTER api_enabled', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_content_label');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_content_label VARCHAR(100) NULL COMMENT ''正文匹配词'' AFTER api_method', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_per_page');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_per_page INT UNSIGNED NOT NULL DEFAULT 30 COMMENT ''单次拉取条数'' AFTER api_content_label', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_last_fetch_at');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_last_fetch_at DATETIME NULL COMMENT ''上次采集时间'' AFTER api_per_page', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='api_last_draw');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN api_last_draw INT UNSIGNED NULL COMMENT ''上次最新期号'' AFTER api_last_fetch_at', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- ------------------------------------------------------------------------------
-- 第三部分（原 lottery_18）：platform_info 采集能力标签字段 fetch_tag
-- 取值：可自动获取 / 自动获取失败 / 地址待适配 / 连接失败 / 不支持采集
-- ------------------------------------------------------------------------------

SET @c := (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='lottery' AND TABLE_NAME='platform_info' AND COLUMN_NAME='fetch_tag');
SET @s := IF(@c=0, 'ALTER TABLE platform_info ADD COLUMN fetch_tag VARCHAR(32) NULL COMMENT ''自动采集能力标签'' AFTER api_last_draw', 'SELECT 1');
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

-- 验证
SELECT code, title, menu_type, sort_order FROM conf_menu WHERE parent_code='system.autofetch' OR code='system.autofetch' ORDER BY sort_order;