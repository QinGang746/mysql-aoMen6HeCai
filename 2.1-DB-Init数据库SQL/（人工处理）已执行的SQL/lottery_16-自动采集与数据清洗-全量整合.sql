-- ==============================================================================
-- lottery_16 自动采集与数据清洗·全量整合（整合 原16-自动采集全量整合 + 原17-线上平台清洗 + 原22-孤儿权限行停用）
-- 生成时间：2026-11-28T11:50:16.300Z（平台清洗段为当前本地库快照，120 个未删除栏目）
-- 用途：线上环境一次性升级 = 建表/菜单/字段 + 平台数据按栏目名同步 + 停用孤儿权限行。
-- 幂等：建表 IF NOT EXISTS；菜单 ON DUPLICATE；加列 information_schema 条件；UPDATE 可重复执行。
-- 匹配规则：平台清洗按 plat_predict_name(栏目名)；重名栏目 1 个（九肖一码）附加 plat_name 防串平台。
-- 注意：只 UPDATE 匹配到的线上行；线上独有栏目不动、本地独有栏目不新建。事务包裹可回滚。
-- ==============================================================================
SET NAMES utf8mb4;
USE lottery;

-- ------------------------------------------------------------------------------
-- 第一部分：自动采集 建表/菜单/调度设置 + platform_info 接口字段 + fetch_tag（原 lottery_16 整合）
-- ------------------------------------------------------------------------------
-- ==============================================================================
-- lottery_19 自动采集·全量整合（整合 lottery_16 建表与菜单 + lottery_17 接口字段 + lottery_18 标签字段）
-- 前置：lottery 库已按 lottery_01 建好，conf_menu 已有 group.system（lottery_10）
-- 幂等：建表 IF NOT EXISTS；菜单/设置 ON DUPLICATE KEY UPDATE；加列 information_schema 条件判断；可重复执行
-- 说明：本文件为 16/17/18 的整合版；原 16/17/18 文件保留，归档/删除由人工操作。
-- ==============================================================================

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

-- ------------------------------------------------------------------------------
-- 第二部分：线上平台数据清洗（本地快照 → 线上，按栏目名匹配；原 lottery_17）
-- ------------------------------------------------------------------------------
START TRANSACTION;

UPDATE platform_info SET plat_name='123开奖', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='实力九肖', plat_web_url='https://zxhvnkj.7tieh-47106-khiqyl.work:16622/topic/185454.html', plat_status=1, plat_sort_no=1, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='实力九肖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='123开奖', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='澳门精华区->红颜白发', plat_web_url='https://jaccdbpu.7oairu-d92tw-fztgv.work:16677/topic/322716.html', plat_status=1, plat_sort_no=15, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='红颜白发' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='123开奖', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='澳门精华区->落荒而逃', plat_web_url='', plat_status=0, plat_sort_no=NULL, api_enabled=0, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag=NULL WHERE plat_predict_name='落荒而逃' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='123开奖', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='澳门精华区->蝇营狗苟', plat_web_url='https://jaccdbpu.7oairu-d92tw-fztgv.work:16677/topic/239347.html', plat_status=1, plat_sort_no=3, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='自动获取失败' WHERE plat_predict_name='蝇营狗苟' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='123开奖', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='澳门精华区->视同陌路', plat_web_url='https://jaccdbpu.7oairu-d92tw-fztgv.work:16677/topic/219190.html', plat_status=1, plat_sort_no=19, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='视同陌路' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='1588', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手九肖->无敌杀手', plat_web_url='https://mm.158873b.com:1888/Article/ar_content/id/1138/tid/77.html', plat_status=1, plat_sort_no=17, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='无敌杀手' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='1588', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手九肖->楼门口排', plat_web_url='https://mm.158873b.com:1888/Article/ar_content/id/1139.html', plat_status=1, plat_sort_no=26, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='楼门口排' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='1588', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='高手九肖->独来独往', plat_web_url='https://mm.158873b.com:1888/Article/ar_content/id/1146.html', plat_status=1, plat_sort_no=9, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='独来独往' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='1588', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='高手九肖->网红高手', plat_web_url='https://mm.158873b.com:1888/Article/ar_content/id/1136.html', plat_status=1, plat_sort_no=8, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='网红高手' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='1588', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手九肖->美丽人生', plat_web_url='https://mm.158873b.com:1888/Article/ar_content/id/1147.html', plat_status=1, plat_sort_no=16, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='美丽人生' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='1588', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手九肖->风火佳人', plat_web_url='https://mm.158873b.com:1888/Article/ar_content/id/1144/tid/77.html', plat_status=1, plat_sort_no=10, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='风火佳人' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论讨->一丘之貉', plat_web_url='', plat_status=0, plat_sort_no=NULL, api_enabled=0, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag=NULL WHERE plat_predict_name='一丘之貉' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='7肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->不幸公园', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/3493/forums/16358047', plat_status=1, plat_sort_no=17, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='不幸公园' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='家野', source_sheet='其它预测', plat_url_name='专注恶梦', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1913/forums/16401007', plat_status=1, plat_sort_no=11, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='专注恶梦' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='8肖', source_sheet='9肖-普通版01', plat_url_name='高手论讨->习惯叶缘', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/46090/forums/16400500', plat_status=1, plat_sort_no=23, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='习惯叶缘' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->优秀作画', plat_web_url='', plat_status=0, plat_sort_no=NULL, api_enabled=0, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag=NULL WHERE plat_predict_name='优秀作画' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->体贴石膏', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/29653/forums/16370189', plat_status=1, plat_sort_no=12, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='体贴石膏' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='高手论讨->停止学生', plat_web_url='https://ypbgeg.o3h1q-wbdqu-onpvfc.work:21033/#/users/1345/forums/16401691', plat_status=1, plat_sort_no=6, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='停止学生' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手论讨->停止武术', plat_web_url='https://ypbgeg.o3h1q-wbdqu-onpvfc.work:21033/#/users/46068/forums/16400523', plat_status=1, plat_sort_no=8, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='停止武术' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='大小', source_sheet='其它预测', plat_url_name='华丽地图', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1266/forums/16404870', plat_status=1, plat_sort_no=12, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='华丽地图' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论讨->可怕项链', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/3307/forums/16405030', plat_status=1, plat_sort_no=23, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='可怕项链' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手论讨->吉祥夏天', plat_web_url='https://ypbgeg.o3h1q-wbdqu-onpvfc.work:21033/#/users/46424/forums/16397792', plat_status=1, plat_sort_no=2, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='吉祥夏天' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论讨->听海', plat_web_url='https://ratseay.agibam-3c5226-rkycc.work/#/users/101886/forums/14243046', plat_status=1, plat_sort_no=18, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='连接失败' WHERE plat_predict_name='听海' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='7肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->唯一强风', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1431/forums/16404400', plat_status=1, plat_sort_no=29, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='唯一强风' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手论讨->天然木马', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/6196/forums/16403948', plat_status=1, plat_sort_no=30, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='天然木马' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->奇怪晚餐', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1258/forums/16327014', plat_status=1, plat_sort_no=13, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='奇怪晚餐' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论讨->奇怪火塘', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/6156/forums/16401767', plat_status=1, plat_sort_no=25, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='奇怪火塘' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论讨->好奇乐曲', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1216/forums/16404248', plat_status=1, plat_sort_no=20, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='好奇乐曲' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='大小', source_sheet='其它预测', plat_url_name='好奇学生', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1745/forums/16403675', plat_status=1, plat_sort_no=13, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='好奇学生' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论讨->孤芳自赏', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/116180/forums/16400988', plat_status=1, plat_sort_no=4, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='孤芳自赏' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='大小', source_sheet='其它预测', plat_url_name='室内安妾', plat_web_url='', plat_status=1, plat_sort_no=14, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='室内安妾' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手论讨->害怕妈祖', plat_web_url='https://ypbgeg.o3h1q-wbdqu-onpvfc.work:21033/#/users/4030/forums/16401198', plat_status=1, plat_sort_no=11, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='害怕妈祖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='7肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->害怕强尼', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/2256/forums/16401927', plat_status=1, plat_sort_no=27, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='害怕强尼' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手论讨->年轻地图', plat_web_url='https://ypbgeg.o3h1q-wbdqu-onpvfc.work:21033/#/users/6046/forums/16401374', plat_status=1, plat_sort_no=16, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='年轻地图' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='家野', source_sheet='其它预测', plat_url_name='强烈台北', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1297/forums/16402994', plat_status=1, plat_sort_no=10, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='强烈台北' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='波色', source_sheet='其它预测', plat_url_name='高手论讨->故弄玄虚', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/116168/forums/16400931', plat_status=1, plat_sort_no=3, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='故弄玄虚' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论讨->文化青春', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1251/forums/16402033', plat_status=1, plat_sort_no=3, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='文化青春' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='波色', source_sheet='其它预测', plat_url_name='高手论讨->新鲜凯蒂', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1724/forums/16403442', plat_status=1, plat_sort_no=4, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='新鲜凯蒂' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->无双棒球', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/3733/forums/16322448', plat_status=1, plat_sort_no=15, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='无双棒球' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->泼辣孔明', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/29671/forums/16308657', plat_status=1, plat_sort_no=18, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='泼辣孔明' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='波色', source_sheet='其它预测', plat_url_name='高手论讨->热爱水手', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/2036/forums/16399991', plat_status=1, plat_sort_no=5, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='热爱水手' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论讨->热爱青春', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1576/forums/16404912', plat_status=1, plat_sort_no=28, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='热爱青春' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='7肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->独特世代', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1262/forums/16405037', plat_status=1, plat_sort_no=28, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='独特世代' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论讨->独特艾玛', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1394/forums/16404481', plat_status=1, plat_sort_no=24, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='独特艾玛' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='7肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->瘦弱作品', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/2638/forums/16405197', plat_status=1, plat_sort_no=30, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='瘦弱作品' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='高手论讨->盐卤香灯', plat_web_url='https://ypbgeg.o3h1q-wbdqu-onpvfc.work:21033/#/users/27764/forums/16398963', plat_status=1, plat_sort_no=4, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='自动获取失败' WHERE plat_predict_name='盐卤香灯' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手论讨->相信八戒', plat_web_url='https://ypbgeg.o3h1q-wbdqu-onpvfc.work:21033/#/users/130827/forums/16109318', plat_status=1, plat_sort_no=5, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='相信八戒' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->短发鸟儿', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/2055/forums/16400011', plat_status=1, plat_sort_no=16, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='短发鸟儿' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='高手论讨->破旧协会', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/30125/forums/16339933', plat_status=1, plat_sort_no=19, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='破旧协会' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手论讨->私人气味', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1689/forums/16400573', plat_status=1, plat_sort_no=24, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='私人气味' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手论讨->秋色宜人', plat_web_url='https://ypbgeg.o3h1q-wbdqu-onpvfc.work:21033/#/users/116132/forums/16481555', plat_status=1, plat_sort_no=3, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='秋色宜人' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论讨->线上晚餐', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1370/forums/16400281', plat_status=1, plat_sort_no=2, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='线上晚餐' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论坛->群情鼎沸', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/116156/forums/16401114', plat_status=1, plat_sort_no=27, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='群情鼎沸' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='家野', source_sheet='其它预测', plat_url_name='落下服装', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/2035/forums/16479553', plat_status=1, plat_sort_no=9, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='落下服装' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手论讨->错过火车', plat_web_url='https://ypbgeg.o3h1q-wbdqu-onpvfc.work:21033/#/users/2056/forums/16399975', plat_status=1, plat_sort_no=6, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='错过火车' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='17图库', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手论讨->陈旧道士', plat_web_url='https://mholmab.3iwfp-up32o-hcfakq.work:21011/#/users/1281/forums/16404860', plat_status=1, plat_sort_no=8, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='陈旧道士' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='AI智能网', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='热门高手->AI无错九肖', plat_web_url='https://qbagughs.ljplq-3izrl-jnuwru.work:16677/topic/661972.html', plat_status=1, plat_sort_no=18, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='AI无错九肖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='AI智能网', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='三肖三码->AI智能分析', plat_web_url='https://qbagughs.ljplq-3izrl-jnuwru.work:16677/', plat_status=1, plat_sort_no=29, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='自动获取失败' WHERE plat_predict_name='AI智能分析' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合宝典', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='解六合宝典->不远千里', plat_web_url='https://okkgvtx.wi4t8-7x7az-qambqw.cyou:17488/topic/485249.html', plat_status=1, plat_sort_no=21, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='不远千里' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合宝典', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='解六合宝典->仁义君子', plat_web_url='https://okkgvtx.wi4t8-7x7az-qambqw.cyou:17488/topic/474640.html', plat_status=1, plat_sort_no=25, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='仁义君子' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合宝典', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='解六合宝典->年老色衰', plat_web_url='https://okkgvtx.wi4t8-7x7az-qambqw.cyou:17488/topic/596179.html', plat_status=1, plat_sort_no=22, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='年老色衰' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合宝典', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='解六合宝典->步调一致', plat_web_url='https://okkgvtx.wi4t8-7x7az-qambqw.cyou:17488/topic/587555.html', plat_status=1, plat_sort_no=23, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='步调一致' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合宝典', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='解六合宝典->破旧月薪', plat_web_url='https://okkgvtx.wi4t8-7x7az-qambqw.cyou:17488/topic/691431.html', plat_status=1, plat_sort_no=24, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='破旧月薪' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合宝典', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='精华帖子->至圣先师', plat_web_url='https://okkgvtx.wi4t8-7x7az-qambqw.cyou:17488/topic/455713.html', plat_status=1, plat_sort_no=14, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='至圣先师' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合宝典', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='解六合宝典', plat_web_url='https://qmausxe.gl82i-zxg40-akzjkd.cyou:17455/#am', plat_status=1, plat_sort_no=19, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='解六合宝典' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合宝典', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='精华帖子->顺从强风', plat_web_url='https://okkgvtx.wi4t8-7x7az-qambqw.cyou:17488/topic/614968.html', plat_status=1, plat_sort_no=20, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='顺从强风' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合联盟', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='九肖专区->奇迹九肖', plat_web_url='https://ddhsvus.h0g2h-q1e0p-itbefr.work:17466/topic/501974.html', plat_status=1, plat_sort_no=21, api_enabled=1, api_method='topic_html', api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='奇迹九肖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合联盟', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='精品帖子->并不遥远', plat_web_url='https://ddhsvus.h0g2h-q1e0p-itbefr.work:17466/topic/563675.html', plat_status=1, plat_sort_no=13, api_enabled=1, api_method='topic_html', api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='并不遥远' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合联盟', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='九肖专区->最准九肖', plat_web_url='https://tfurvaa.h0g2h-q1e0p-itbefr.work:17466/topic/501965.html', plat_status=1, plat_sort_no=NULL, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='最准九肖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合联盟', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='九肖专区->神准九肖', plat_web_url='https://tfurvaa.h0g2h-q1e0p-itbefr.work:17466/topic/501965.html', plat_status=1, plat_sort_no=10, api_enabled=1, api_method='topic_html', api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='神准九肖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='六合联盟', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='九肖专区->神算九肖', plat_web_url='https://tfurvaa.h0g2h-q1e0p-itbefr.work:17466/topic/501976.html', plat_status=1, plat_sort_no=10, api_enabled=1, api_method='topic_html', api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='神算九肖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='吕洞宾', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='精华资料->诗情画意', plat_web_url='https://oxfeyxi.eycx8-v5094-mgqxfq.work:17477/topic/448299.html', plat_status=1, plat_sort_no=7, api_enabled=1, api_method='topic_html', api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='诗情画意' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='大三巴', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='九肖中特', plat_web_url='https://wayjdbl.mw32x-4bhgv-vshsms.work:17455/#am', plat_status=1, plat_sort_no=1, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='九肖中特' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='大三巴', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='精英高手->客似云来', plat_web_url='https://wayjdbl.mw32x-4bhgv-vshsms.work:17455/topic/463969.html', plat_status=1, plat_sort_no=12, api_enabled=1, api_method='topic_html', api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='客似云来' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='大上海', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='一肖一码', plat_web_url='https://vqyjnlug.qt1u6-vqjjl-vkdnzw.work:16655/', plat_status=1, plat_sort_no=7, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='连接失败' WHERE plat_predict_name='一肖一码' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='大上海', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='精华资料->心慌意乱', plat_web_url='https://npolbmz.bdifu-4iki7-wujqdf.work:17488/topic/548973.html', plat_status=1, plat_sort_no=26, api_enabled=1, api_method='topic_html', api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='心慌意乱' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='张果老', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='精华资料->九肖特中->入骨思念', plat_web_url='https://ovblqiw.gezc2-djl7w-boaxne.work:17488/topic/448460.html', plat_status=1, plat_sort_no=5, api_enabled=1, api_method='topic_html', api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='入骨思念' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='张果老', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手资料->发财九肖->生人勿近', plat_web_url='https://ovblqiw.gezc2-djl7w-boaxne.work:17488/topic/448492.html', plat_status=1, plat_sort_no=5, api_enabled=1, api_method='topic_html', api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='生人勿近' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='抓码王', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='精华资料->一颦一笑', plat_web_url='https://sveprvh.8igvt-eb6tv-flehzf.work:17477/topic/511528.html', plat_status=1, plat_sort_no=8, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='一颦一笑' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='抓码王', plat_type='2肖', source_sheet='其它预测', plat_url_name='绝杀两肖->不刊之论', plat_web_url='https://sveprvh.8igvt-eb6tv-flehzf.work:17477/topic/439193.html', plat_status=1, plat_sort_no=7, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='不刊之论' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='抓码王', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='九肖一码', plat_web_url='', plat_status=0, plat_sort_no=NULL, api_enabled=0, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag=NULL WHERE plat_predict_name='九肖一码' AND deleted_at IS NULL AND plat_name='抓码王';
UPDATE platform_info SET plat_name='抓码王', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手贴->无错九肖->亡羊补牢', plat_web_url='https://iufhxgr.8igvt-eb6tv-flehzf.work:17477/topic/439180.html', plat_status=1, plat_sort_no=17, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='亡羊补牢' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='抓码王', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='高手榜->四肖八码->恍然大悟', plat_web_url='https://sveprvh.8igvt-eb6tv-flehzf.work:17477/topic/439215.html', plat_status=1, plat_sort_no=6, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='恍然大悟' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='抓码王', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='精华资料->悲喜交集', plat_web_url='https://sveprvh.8igvt-eb6tv-flehzf.work:17477/topic/485084.html', plat_status=1, plat_sort_no=7, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='悲喜交集' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='抓码王', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='精华资料->悲天悯人', plat_web_url='https://iufhxgr.8igvt-eb6tv-flehzf.work:17477/topic/485544.html', plat_status=1, plat_sort_no=14, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='悲天悯人' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='抓码王', plat_type='波色', source_sheet='其它预测', plat_url_name='接踵而至', plat_web_url='https://sveprvh.8igvt-eb6tv-flehzf.work:17477/topic/439196.html', plat_status=1, plat_sort_no=1, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='接踵而至' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='抓码王', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手资料->栩栩如生', plat_web_url='https://wdpqveqo.efkdrr-ctvtm-kkrehx.work:16644/topic/438182.html', plat_status=1, plat_sort_no=6, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='地址待适配' WHERE plat_predict_name='栩栩如生' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='抓码王', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手贴->正弦定理', plat_web_url='https://iufhxgr.8igvt-eb6tv-flehzf.work:17477/topic/473521.html', plat_status=1, plat_sort_no=12, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='正弦定理' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='抓码王', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='高手榜->纵横四肖', plat_web_url='https://sveprvh.8igvt-eb6tv-flehzf.work:17477/topic/531806.html', plat_status=1, plat_sort_no=5, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='纵横四肖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='抓码王', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='精华资料->苍劲有力', plat_web_url='https://wdpqveqo.efkdrr-ctvtm-kkrehx.work:16644/topic/560533.html', plat_status=1, plat_sort_no=9, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='地址待适配' WHERE plat_predict_name='苍劲有力' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='澳门关云', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='9肖8码', plat_web_url='https://tmeylgt.1kfsv-opr0i-mjtvzb.work:17455/#am', plat_status=1, plat_sort_no=20, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='9肖8码' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='澳门天空', plat_type='6肖', source_sheet='4肖6肖7肖', plat_url_name='六肖中特->杨进心水', plat_web_url='https://mm.737799.cc:1888/art_gsb/8142', plat_status=1, plat_sort_no=26, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='杨进心水' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='灵蛇网', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='九肖一码', plat_web_url='https://zsshnok.iism3-e5t4z-jlykmo.work:16644/#am', plat_status=1, plat_sort_no=4, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='地址待适配' WHERE plat_predict_name='九肖一码' AND deleted_at IS NULL AND plat_name='灵蛇网';
UPDATE platform_info SET plat_name='灵蛇网', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='九肖专区->亡在旦夕', plat_web_url='https://hlipjii.kudw7-4x8s0-mnkijc.work:17477/topic/622154.html', plat_status=1, plat_sort_no=29, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='自动获取失败' WHERE plat_predict_name='亡在旦夕' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='灵蛇网', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='九肖专区->半斤八两', plat_web_url='https://hlipjii.kudw7-4x8s0-mnkijc.work:17477/topic/622278.html', plat_status=1, plat_sort_no=25, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='半斤八两' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='灵蛇网', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='九肖专区->福星高照', plat_web_url='https://hlipjii.kudw7-4x8s0-mnkijc.work:17477/topic/622269.html', plat_status=1, plat_sort_no=15, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='福星高照' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='九肖高手专区->六合宝典站', plat_web_url='https://mm.737799.cc:1888/art_zhuanqu/9813', plat_status=1, plat_sort_no=9, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='六合宝典站' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='九肖高手专区->六合彩论坛', plat_web_url='https://mm.737799.cc:1888/art_zhuanqu/9812', plat_status=1, plat_sort_no=11, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='六合彩论坛' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='波色', source_sheet='其它预测', plat_url_name='新澳贴->兴趣部落', plat_web_url='https://11.246180.com:1888/Article.Aspx?ListId=247&id=53529', plat_status=1, plat_sort_no=2, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='兴趣部落' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='四肖高手专区->天线宝宝', plat_web_url='https://mm.737799t.com:1888/art_zhuanqu/9840', plat_status=1, plat_sort_no=2, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='天线宝宝' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='四肖高手专区->报财神童', plat_web_url='https://kk.737799t.com:1888/art_zhuanqu/9834', plat_status=1, plat_sort_no=4, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='报财神童' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='四肖高手专区->救世观音', plat_web_url='https://kk.737799t.com:1888/art_zhuanqu/9838', plat_status=1, plat_sort_no=3, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='救世观音' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='九肖高手专区->澳门夜明珠', plat_web_url='https://mm.737799.cc:1888/art_zhuanqu/9810', plat_status=1, plat_sort_no=22, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='澳门夜明珠' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='澳门小鱼儿', plat_web_url='https://kk.737799.cc:1888/art_zhuanqu/9807', plat_status=1, plat_sort_no=21, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='澳门小鱼儿' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手榜->澳门铁粉', plat_web_url='https://mm.737799.cc:1888/art_gsb/8135', plat_status=1, plat_sort_no=28, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='澳门铁粉' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='澳门闲情网', plat_web_url='https://mm.737799.cc:1888/art_zhuanqu/9805', plat_status=1, plat_sort_no=2, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='澳门闲情网' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='9肖', source_sheet='9肖-精选版', plat_url_name='独家9肖', plat_web_url='https://kk.737799a.com:1888/', plat_status=0, plat_sort_no=1, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='独家9肖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='精准四肖', plat_web_url='https://kk.737799t.com:1888/', plat_status=1, plat_sort_no=1, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='精准四肖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='独家', plat_type='4肖', source_sheet='其它预测', plat_url_name='精杀四肖', plat_web_url='https://kk.737799t.com:1888/', plat_status=1, plat_sort_no=6, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='精杀四肖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='白小姐', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='公西柔是', plat_web_url='https://jaccdbpu.7oairu-d92tw-fztgv.work:16677/topic/244754.html', plat_status=1, plat_sort_no=27, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='公西柔是' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='红牛网', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='高手专区->无错九肖王', plat_web_url='https://fff01.97fhw8826gg.com:8826/bbs/bbs04.html', plat_status=1, plat_sort_no=7, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='地址待适配' WHERE plat_predict_name='无错九肖王' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='老奇人', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='四肖四码', plat_web_url='https://xinknbn.8sagv-ztsrk-wijvzv.work:17455/#am', plat_status=1, plat_sort_no=10, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='四肖四码' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='老奇人', plat_type='4肖', source_sheet='4肖6肖7肖', plat_url_name='精华资料->流水四肖', plat_web_url='https://xinknbn.8sagv-ztsrk-wijvzv.work:17455/topic/697927.html', plat_status=1, plat_sort_no=11, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='流水四肖' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='金牛版', plat_type='2肖', source_sheet='其它预测', plat_url_name='无措杀料->不伏烧埋', plat_web_url='', plat_status=1, plat_sort_no=8, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='不支持采集' WHERE plat_predict_name='不伏烧埋' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='金牛网', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='九肖30码', plat_web_url='https://emrpdc.trlfo-kjhah-shivti.work/#/galleries/16400123', plat_status=1, plat_sort_no=13, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='地址待适配' WHERE plat_predict_name='九肖30码' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='金牛网', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='九肖十码', plat_web_url='https://kdpzeu.empoo-6pu1d-attbik.work/#/galleries/16400456', plat_status=1, plat_sort_no=14, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='地址待适配' WHERE plat_predict_name='九肖十码' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='铁算盘', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='特料转区->七口八嘴', plat_web_url='https://ldartzk.zmlic-e5yw5-htkgtr.work:16677/topic/222658.html', plat_status=1, plat_sort_no=22, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='地址待适配' WHERE plat_predict_name='七口八嘴' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='铁算盘', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='澳门精华区->幸福时光', plat_web_url='', plat_status=0, plat_sort_no=NULL, api_enabled=0, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag=NULL WHERE plat_predict_name='幸福时光' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='雷锋网', plat_type='9肖', source_sheet='9肖-普通版02', plat_url_name='优质资料->全网最精准', plat_web_url='https://htbrlqb.ob4dq-uq6yr-tosfif.work:17466/topic/382374.html', plat_status=1, plat_sort_no=9, api_enabled=1, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag='可自动获取' WHERE plat_predict_name='全网最精准' AND deleted_at IS NULL;
UPDATE platform_info SET plat_name='雷锋网', plat_type='9肖', source_sheet='9肖-普通版01', plat_url_name='高手榜->宝宝九肖', plat_web_url='', plat_status=0, plat_sort_no=NULL, api_enabled=0, api_method=NULL, api_content_label=NULL, api_per_page=30, fetch_tag=NULL WHERE plat_predict_name='宝宝九肖' AND deleted_at IS NULL;

COMMIT;

-- ------------------------------------------------------------------------------
-- 第三部分：停用「命中结算」孤儿权限行（原 lottery_22）
-- ------------------------------------------------------------------------------
-- ==============================================================================
-- lottery_22 停用「命中结算」孤儿权限行
-- 背景：历史遗留"有权限行、无界面"的命中结算行，两个环境代码不同：
--   线上：system.insights.settle（parent=system.insights, menu_type=tab, path=NULL）
--   本地/旧库：admin.settle（parent=group.system, menu_type=item, path=NULL）
--   前端系统版 VIEWS 无对应 tab；命中结算实际由后端 settlePendingRecords() 开奖后自动执行，无需独立页。
-- 处理：status=0 停用（保留行与授权痕迹，权限树/侧边栏不再显示）；幂等可重复执行。
-- 回滚：UPDATE conf_menu SET status=1 WHERE code IN ('system.insights.settle','admin.settle');
-- ==============================================================================

UPDATE conf_menu SET status = 0 WHERE code IN ('system.insights.settle', 'admin.settle');

-- 验证：存在的行应返回 status=0
SELECT code, title, parent_code, menu_type, status FROM conf_menu WHERE code IN ('system.insights.settle', 'admin.settle');

-- 验证：线上标签分布
SELECT fetch_tag, COUNT(*) n FROM platform_info WHERE deleted_at IS NULL GROUP BY fetch_tag ORDER BY n DESC;
