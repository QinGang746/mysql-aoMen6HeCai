-- ==============================================================================
-- lottery 库：建库建表（DDL）  ——  共 5 张表，已是最终结构，新环境只需按下面两步执行：
--   1) 本文件  lottery_01-建库建表(DDL).sql
--   2) lottery_02-插入数据(DML).sql
-- 执行：mysql --default-character-set=utf8mb4 -uroot -p < "lottery_01-建库建表(DDL).sql"
--
-- 两张表的 id 关联（重点）：
--   prediction_record.platform_id  ->  platform_info.id
--   关联口径：prediction_record.platform_name = platform_info.plat_name
--             且 prediction_record.channel_name = platform_info.plat_predict_name
--   没有建外键（和现有库保持一致）；数据文件里 platform_info 带着固定 id 导入，
--   prediction_record 的 platform_id 也是对应的固定值，两边一次性对齐，不依赖执行顺序。
--   以后在 platform_info 新增平台，直接 INSERT（不写 id，自动递增即可），不要重排已有 id。
-- 注意：用 CREATE TABLE IF NOT EXISTS，表已存在时会被跳过（不会改结构）；要重建请先手动 DROP。
-- ==============================================================================

CREATE DATABASE IF NOT EXISTS lottery DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE lottery;

-- ---------------------------------------------------------------
-- 1. 农历与春节日期配置表
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS lunar_calendar (
  lunar_year      SMALLINT UNSIGNED NOT NULL COMMENT '农历年，如 2026',
  spring_festival DATE              NOT NULL COMMENT '该农历年正月初一（公历）',
  ganzhi          VARCHAR(10)       NOT NULL COMMENT '天干地支，如：甲辰、乙巳',
  created_at      DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at      DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (lunar_year)
) ENGINE=InnoDB COMMENT='农历与春节日期配置表';


-- ---------------------------------------------------------------
-- 2. 历史开奖记录表（极简不拆列版 - 优化 NULL 约束与特码逻辑）
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS draw_history (
  id              INT UNSIGNED      NOT NULL COMMENT '业务主键/接口记录ID',
  draw_year       SMALLINT UNSIGNED NOT NULL COMMENT '公历年',
  issue_number    VARCHAR(10)       NOT NULL COMMENT '期数，如 001',
  draw_date       DATE              NOT NULL COMMENT '开奖日期',
  week_day        TINYINT UNSIGNED  NOT NULL COMMENT '星期几：1-周一 ... 7-周日',
  lunar_year      SMALLINT UNSIGNED NOT NULL COMMENT '农历年',

  -- 核心：不拆列，使用 JSON 数组整体存储（待开奖时允许为 NULL）
  -- 约定：数组前6个为正码，最后1个为特码
  numbers         JSON              NULL     COMMENT '7个开奖号码，如 [1, 12, 23, 34, 45, 49, 7]',
  zodiacs         JSON              NULL     COMMENT '对应的7个生肖，如 ["鼠","牛","虎","兔","龙","蛇","马"]',
  colors          JSON              NULL     COMMENT '对应的7个波色，如 ["红","蓝","红","绿","蓝","红","绿"]',
  wuxings         JSON              NULL     COMMENT '对应的7个五行，如 ["金","木","水","火","土","金","木"]',

  -- 冗余单字段：特码（直接取 JSON 数组最后一个元素，待开奖时允许为 NULL）
  -- 生成列：由 MySQL 自动从 JSON 最后一个元素计算，写入时不要手动赋值
  special_number  TINYINT UNSIGNED  GENERATED ALWAYS AS (CAST(JSON_EXTRACT(numbers, '$[6]') AS UNSIGNED)) STORED COMMENT '特码号码（numbers 最后一个元素，自动计算）',
  special_zodiac  CHAR(1)           GENERATED ALWAYS AS (JSON_UNQUOTE(JSON_EXTRACT(zodiacs, '$[6]'))) STORED COMMENT '特码生肖（zodiacs 最后一个元素，自动计算）',
  special_color   CHAR(1)           GENERATED ALWAYS AS (JSON_UNQUOTE(JSON_EXTRACT(colors, '$[6]'))) STORED COMMENT '特码波色（colors 最后一个元素：红/蓝/绿，自动计算）',
  special_wuxing  CHAR(1)           GENERATED ALWAYS AS (JSON_UNQUOTE(JSON_EXTRACT(wuxings, '$[6]'))) STORED COMMENT '特码五行（wuxings 最后一个元素：金木水火土，自动计算）',

  -- 业务控制与扩展字段
  status          TINYINT UNSIGNED  NOT NULL DEFAULT 0 COMMENT '状态：0-待开奖, 1-已开奖, 2-数据异常',
  remark          VARCHAR(255)      NULL     COMMENT '备注信息',
  created_at      DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at      DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

  PRIMARY KEY (id),
  UNIQUE KEY uk_year_issue (draw_year, issue_number),
  KEY idx_draw_date (draw_date),  -- 同一天可能有多期（如 2022-05-02、2025-05-24），不能设唯一
  KEY idx_lunar_year (lunar_year),
  KEY idx_status (status),
  KEY idx_special_number (special_number),
  KEY idx_special_color (special_color),
  KEY idx_special_wuxing (special_wuxing),
  CONSTRAINT chk_draw_len CHECK (
    (numbers IS NULL OR JSON_LENGTH(numbers) = 7) AND
    (zodiacs IS NULL OR JSON_LENGTH(zodiacs) = 7) AND
    (colors  IS NULL OR JSON_LENGTH(colors)  = 7) AND
    (wuxings IS NULL OR JSON_LENGTH(wuxings) = 7)
  ),
  CONSTRAINT chk_draw_status CHECK (status <> 1 OR numbers IS NOT NULL)
) ENGINE=InnoDB COMMENT='历史开奖记录流水表（极简不拆列版）';


-- ---------------------------------------------------------------
-- 3. 平台表：平台 × 预测名称（先于预测记录表创建，后者通过 platform_id 关联它）
--    字段前缀 plat_ = 来自“生肖提取图”截图；ai_NN_ = 来自“排行分析-AI分析”截图（拼音命名，序号与截图列顺序一致）
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS platform_info (
  id                          BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT COMMENT '主键',

  -- ===== 来自截图表格的字段（前缀 plat_）=====
  plat_type                   VARCHAR(20)       NOT NULL COMMENT '类型：9肖、8肖、7肖、6肖、4肖、波色、杀4肖、杀2肖、家野、大小 等',
  plat_name                   VARCHAR(100)      NOT NULL COMMENT '平台：独家、17图库、抓码王、六合宝典 等',
  plat_predict_name           VARCHAR(100)      NOT NULL COMMENT '平台预测名称（截图“网址”列，已去掉【01】这类序号），如 独家9肖、澳门闲情网',
  plat_url_name               VARCHAR(200)      NULL     COMMENT '平台预测原始栏目路径（对应 prediction_record.channel_url_name，如 高手论讨->盐卤香灯）；有多种写法时取记录最多的一种',
  plat_web_url                VARCHAR(500)      NULL     COMMENT '平台网页地址（完整可访问的 http(s) 链接，对应 prediction_record.url_target）',
  plat_url_display            VARCHAR(500)      NULL     COMMENT 'URL 展示给用户看的地址（页面显示文本，可能不是完整链接，对应 prediction_record.url_display）',
  source_sheet                VARCHAR(40)       NULL     COMMENT '来源 sheet（与 prediction_record.source_sheet 一致，如 9肖-精选版）；跨多个 sheet 时取最近一期所在的那个',
  plat_remark                 VARCHAR(500)      NULL     COMMENT '备注（截图“备注”列，如 优质平台：3月16连、5月15连）',
  plat_reminder               VARCHAR(100)      NULL     COMMENT '提醒（截图“提醒”列，如 6连中了、3断了）',
  plat_hist_max_hit           VARCHAR(30)       NULL     COMMENT '历史连中（截图“历史连中”列，如 最高24连）',
  plat_hist_max_miss          VARCHAR(30)       NULL     COMMENT '历史连断（截图“历史连断”列，如 最高3断）',

  -- ===== 补充字段 =====
  plat_sort_no                SMALLINT UNSIGNED NULL     COMMENT '排序号（截图“序号”列，仅用于展示排序）',
  plat_status                 TINYINT UNSIGNED  NOT NULL DEFAULT 1 COMMENT '状态：1-启用, 0-停用',

  -- ===== AI 分析字段（前缀 ai_{序号}_，序号与截图列顺序一致）=====
  ai_01_pingtai_dengji_fenxi  VARCHAR(500)      NULL     COMMENT 'AI-01 平台等级分析：如 王者平台：仅2断+死亡7（最低），月均85.03%（最高）',
  ai_02_jinqi_qushi           VARCHAR(50)       NULL     COMMENT 'AI-02 近期趋势：如 → 中等稳定、↗ 近期回升、↘ 近期下滑',
  ai_03_wendingxing_pingfen   DECIMAL(4,1)      NULL     COMMENT 'AI-03 稳定性评分：如 82.9',
  ai_04_fengxian_dengji       VARCHAR(20)       NULL     COMMENT 'AI-04 风险等级：低风险/中风险/高风险',
  ai_05_lianzhong_wendingxing VARCHAR(50)       NULL     COMMENT 'AI-05 连中稳定性：如 14连/3断=4.7倍',
  ai_06_yuedu_bodong          VARCHAR(50)       NULL     COMMENT 'AI-06 月度波动：如 14.72% 加星标；缺数据时为 数据不全',
  ai_07_tuijian_zhishu        VARCHAR(10)       NULL     COMMENT 'AI-07 推荐指数：五星制文本，如 ★★★★☆',
  ai_08_shiyong_changjing     VARCHAR(50)       NULL     COMMENT 'AI-08 使用场景：如 主力+长期、辅助+观察、观察中、避免使用',
  ai_09_shuju_wanzhengdu      VARCHAR(30)       NULL     COMMENT 'AI-09 数据完整度：如 100% 完整、60% 部分',
  ai_10_zonghe_paiming        SMALLINT UNSIGNED NULL     COMMENT 'AI-10 综合排名：数字，截图中的 # 号已去掉（#19 存 19）',
  ai_11_hexin_youshi          VARCHAR(100)      NULL     COMMENT 'AI-11 核心优势：如 独家资源、超高连中稳定性',

  personal_remark             VARCHAR(500)      NULL     COMMENT '个人备注（自己手工填写，不来自截图）',
  created_at                  DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at                  DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '修改时间',
  deleted_at                  DATETIME          NULL     COMMENT '软删除时间（NULL=未删除）',

  PRIMARY KEY (id),
  UNIQUE KEY uk_plat (plat_type, plat_name, plat_predict_name),
  KEY idx_plat_name (plat_name),
  KEY idx_plat_predict_name (plat_predict_name),
  KEY idx_plat_status (plat_status)
) ENGINE=InnoDB COMMENT='平台表（平台 × 预测名称）';


-- ---------------------------------------------------------------
-- 4. 预测记录表：每个平台 × 每期 × 每种预测玩法 一行
-- 期数关联：draw_year + issue_number 与 draw_history 对应（issue_number 与开奖表一致，如 '182'）
-- 平台关联：platform_id -> platform_info.id
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS prediction_record (
  id                 BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT COMMENT '主键',

  -- 期次
  draw_date          DATE              NOT NULL COMMENT '开奖日期（原表“时间”）',
  draw_year          SMALLINT UNSIGNED NOT NULL COMMENT '年份，如 2026',
  issue_number       VARCHAR(10)       NOT NULL COMMENT '期数，如 182（与 draw_history.issue_number 对应）',

  -- 预测类型
  predict_type       ENUM('9肖','8肖','7肖','6肖','4肖','2肖','大小','单双','家野','波色')
                                       NOT NULL COMMENT '预测类型',

  -- 平台信息
  platform_id        BIGINT UNSIGNED   NULL     COMMENT '平台表 platform_info.id（按 platform_name+channel_name 关联）',
  platform_name      VARCHAR(100)      NOT NULL COMMENT '平台名称，如 独家、17图库、灵蛇网',
  channel_url_name   VARCHAR(200)      NULL     COMMENT '栏目原始名称/路径（保留 -> 层级，如 高手论讨->盐卤香灯）',
  channel_name       VARCHAR(200)      NULL     COMMENT '栏目/帖子名，如 高手论讨->盐卤香灯',
  source_sheet       VARCHAR(40)       NOT NULL COMMENT '来源sheet，如 9肖-精选版、4肖6肖7肖',
  url_display        VARCHAR(500)      NULL     COMMENT '平台url展示地址（原表去掉备注后的文本）',
  url_target         VARCHAR(500)      NULL     COMMENT '平台url实际跳转地址（完整可用的 http(s) 地址，否则 NULL）',

  -- 预测结果
  prediction_content VARCHAR(255)      NOT NULL COMMENT '预测内容，如 猪马狗猴虎牛鸡羊蛇；波色为 绿波、蓝波',
  killed_content     VARCHAR(255)      NULL     COMMENT '被杀内容（原表“被杀”列）',
  hit_result         ENUM('命中','未命中','待开奖') NOT NULL DEFAULT '待开奖' COMMENT '预测结果',

  -- 备注与录入追溯
  remark             VARCHAR(255)      NULL     COMMENT '备注（如 可上午、等6点后更新）',
  source_file        VARCHAR(255)      NULL     COMMENT '来源文件名',
  source_row         SMALLINT UNSIGNED NULL     COMMENT '来源行号（原表第几行）',
  import_batch       VARCHAR(40)       NULL     COMMENT '录入批次，如 20260715-092920',

  -- 通用字段
  created_at         DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '入库时间',
  updated_at         DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '最后更新时间（如开奖后回填结果）',
  deleted_at         DATETIME          NULL     COMMENT '软删除时间（NULL=未删除）',

  PRIMARY KEY (id),
  -- 唯一键：日期 + 期数 + 平台名 + 栏目（不含来源 sheet；同一平台可以从一个 sheet 挪到另一个 sheet）
  UNIQUE KEY uk_record (draw_date, issue_number, platform_name, channel_name),
  KEY idx_platform_id (platform_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='预测记录表（平台×期×预测类型）';


-- ---------------------------------------------------------------
-- 5. 用户账号表：平台账号的登录与注册，三种角色
--    super_admin 超级管理员（内置账号 admin）／ admin 管理员 ／ user 普通用户
--    安全约定：password_hash 只存哈希（bcrypt/argon2），绝不存明文；
--              内置 admin 的 password_hash 为空、status=2（待激活），设置密码前不能登录；
--              内置账号不可删除/停用/降级——表里只约束“admin 必须是超级管理员”，其余规则在应用层校验。
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS conf_user_account (
  id                BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT COMMENT '主键',

  -- ===== 登录凭证 =====
  username          VARCHAR(50)       NOT NULL COMMENT '登录名，全库唯一（不区分大小写：Admin 与 admin 视为同一个）',
  password_hash     VARCHAR(255)      NULL     COMMENT '密码哈希（bcrypt/argon2），绝不存明文；NULL=尚未设置密码，不能登录',
  password_changed_at DATETIME        NULL     COMMENT '最后一次修改密码时间',
  must_change_pwd   TINYINT UNSIGNED  NOT NULL DEFAULT 0 COMMENT '下次登录是否必须改密码：1-是, 0-否',

  -- ===== 角色与状态 =====
  role              ENUM('super_admin','admin','user') NOT NULL DEFAULT 'user'
                                      COMMENT '角色：super_admin-超级管理员, admin-管理员, user-普通用户',
  status            TINYINT UNSIGNED  NOT NULL DEFAULT 1
                                      COMMENT '状态：0-禁用, 1-正常, 2-待激活(未设密码或待审核), 3-锁定(多次输错密码)',
  is_builtin        TINYINT UNSIGNED  NOT NULL DEFAULT 0 COMMENT '是否系统内置账号：1-是（不可删除/停用/降级）, 0-否',

  -- ===== 个人资料 =====
  nickname          VARCHAR(50)       NULL     COMMENT '昵称/显示名',
  email             VARCHAR(100)      NULL     COMMENT '邮箱，唯一（可为空，空值不参与唯一判断）',
  phone             VARCHAR(20)       NULL     COMMENT '手机号，唯一（可为空）',

  -- ===== 注册与登录追踪 =====
  register_source   ENUM('self','admin','system') NOT NULL DEFAULT 'self'
                                      COMMENT '注册来源：self-自助注册, admin-管理员创建, system-系统内置',
  register_ip       VARCHAR(45)       NULL     COMMENT '注册时 IP（兼容 IPv6，最长 45 字符）',
  last_login_at     DATETIME          NULL     COMMENT '最近登录时间',
  last_login_ip     VARCHAR(45)       NULL     COMMENT '最近登录 IP',
  login_fail_count  TINYINT UNSIGNED  NOT NULL DEFAULT 0 COMMENT '连续登录失败次数（登录成功清零）',
  locked_until      DATETIME          NULL     COMMENT '锁定到何时；NULL 或早于当前时间表示未锁定',

  -- ===== 通用字段 =====
  remark            VARCHAR(255)      NULL     COMMENT '备注',
  created_by        BIGINT UNSIGNED   NULL     COMMENT '创建人（conf_user_account.id）；自助注册/系统内置为 NULL',
  created_at        DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at        DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '修改时间',
  deleted_at        DATETIME          NULL     COMMENT '软删除时间（NULL=未删除）；删除后登录名仍被占用',

  PRIMARY KEY (id),
  UNIQUE KEY uk_username (username),
  UNIQUE KEY uk_email (email),
  UNIQUE KEY uk_phone (phone),
  KEY idx_role_status (role, status),
  CONSTRAINT chk_user_status  CHECK (status IN (0, 1, 2, 3)),
  CONSTRAINT chk_user_flags   CHECK (must_change_pwd IN (0, 1) AND is_builtin IN (0, 1)),
  -- 登录名 admin 必须是超级管理员，不能被改成别的角色，也不能被普通账号占用
  CONSTRAINT chk_admin_is_super CHECK (username <> 'admin' OR role = 'super_admin'),
  -- 内置账号必须是超级管理员
  CONSTRAINT chk_builtin_is_super CHECK (is_builtin = 0 OR role = 'super_admin')
) ENGINE=InnoDB COMMENT='用户账号表（平台登录/注册，超级管理员/管理员/普通用户）';
