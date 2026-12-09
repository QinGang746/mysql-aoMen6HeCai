-- ============================================================
-- lottery_09 整合升级脚本（已执行 01~08 后执行一次）
--
-- 本文件合并原 09 / 10 / 17 三个脚本，避免升级时漏执行：
--   1. 手机端菜单历史标记统一（mobile_visible）
--   2. 5 个来源 sheet 的平台排序号（113 行）
--   3. 登录检查操作审计表 conf_user_action_log
--   4. 登录检查 5 个页内 Tab 权限 + 已有页面授权回填
--
-- 说明：
--   - 幂等，可重复执行；只更新上述数据并新增审计表，不改现有表结构。
--   - 平台排序段会先清空 5 个 sheet 的 plat_sort_no，再按清单回填；
--     未列入清单的栏目排序号会变为空（排在最后）。
--   - 执行前建议备份 conf_menu / conf_user_menu / platform_info。
--   - 手机端权限已与电脑端统一，不依赖 mobile_visible；该段仅为历史标记统一。
--   - 07/08 会把部分页面 mobile_visible 重置为 0，如需保留标记，请在 07/08 之后执行。
-- 应用：
--   node scripts/apply_sql_file.mjs "lottery_09_整合版-手机端菜单-平台排序-登录检查扩展.sql"
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

UPDATE `conf_menu`
SET `mobile_visible` = 1
WHERE `code` IN (
  'platform.quality',
  'platform.extract',
  'admin.predictions',
  'admin.sync',
  'config.users',
  'config.permissions',
  'config.loginCheck',
  'config.platforms'
);

SELECT `code`, `title`, `path`, `mobile_visible`
FROM `conf_menu`
WHERE `code` IN (
  'platform.quality',
  'platform.extract',
  'admin.predictions',
  'admin.sync',
  'config.users',
  'config.permissions',
  'config.loginCheck',
  'config.platforms'
)
ORDER BY `sort_order`, `code`;

-- ============================================================
-- 平台排序号：只修改 plat_sort_no，不改名称/来源/预测数据
-- 说明：排序号升序 → 空值最后 → id；相同排序号按 id
-- 注意：9肖-普通版02 的「123开奖/实力九肖」不在该 sheet（当前登记在 9肖-普通版01），因此普通02从 2 开始
-- ============================================================
START TRANSACTION;

-- 先清空这 5 个 sheet 的历史排序号，保证未列出的栏目排在最后
UPDATE platform_info
SET plat_sort_no = NULL
WHERE deleted_at IS NULL
  AND source_sheet IN ('9肖-精选版','9肖-普通版01','9肖-普通版02','4肖6肖7肖','其它预测');

UPDATE platform_info p
JOIN (
  SELECT '9肖-精选版' AS sheet, '独家' AS plat, '独家9肖' AS channel, 1 AS sort_no UNION ALL
  SELECT '9肖-精选版' AS sheet, '独家' AS plat, '澳门闲情网' AS channel, 2 AS sort_no UNION ALL
  SELECT '9肖-精选版' AS sheet, '123开奖' AS plat, '蝇营狗苟' AS channel, 3 AS sort_no UNION ALL
  SELECT '9肖-精选版' AS sheet, '17图库' AS plat, '盐卤香灯' AS channel, 4 AS sort_no UNION ALL
  SELECT '9肖-精选版' AS sheet, '张果老' AS plat, '入骨思念' AS channel, 5 AS sort_no UNION ALL
  SELECT '9肖-精选版' AS sheet, '17图库' AS plat, '停止学生' AS channel, 6 AS sort_no UNION ALL
  SELECT '9肖-精选版' AS sheet, '吕洞宾' AS plat, '诗情画意' AS channel, 7 AS sort_no UNION ALL
  SELECT '9肖-精选版' AS sheet, '1588' AS plat, '网红高手' AS channel, 8 AS sort_no UNION ALL
  SELECT '9肖-精选版' AS sheet, '1588' AS plat, '独来独往' AS channel, 9 AS sort_no UNION ALL
  SELECT '9肖-精选版' AS sheet, '六合联盟' AS plat, '神算九肖' AS channel, 10 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '123开奖' AS plat, '实力九肖' AS channel, 1 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '大三巴' AS plat, '九肖中特' AS channel, 1 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '17图库' AS plat, '吉祥夏天' AS channel, 2 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '17图库' AS plat, '秋色宜人' AS channel, 3 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '灵蛇网' AS plat, '九肖一码' AS channel, 4 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '17图库' AS plat, '相信八戒' AS channel, 5 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '17图库' AS plat, '错过火车' AS channel, 6 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '大上海' AS plat, '一肖一码' AS channel, 7 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '17图库' AS plat, '停止武术' AS channel, 8 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '独家' AS plat, '六合宝典站' AS channel, 9 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '1588' AS plat, '风火佳人' AS channel, 10 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '17图库' AS plat, '害怕妈祖' AS channel, 11 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '抓马王' AS plat, '正弦定理' AS channel, 12 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '六合联盟' AS plat, '并不遥远' AS channel, 13 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '金牛网' AS plat, '九肖十码' AS channel, 14 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '123开奖' AS plat, '红颜白发' AS channel, 15 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '17图库' AS plat, '年轻地图' AS channel, 16 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '1588' AS plat, '无敌杀手' AS channel, 17 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, 'AI智能网' AS plat, 'AI无错九肖' AS channel, 18 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '123开奖' AS plat, '视同陌路' AS channel, 19 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '澳门关云' AS plat, '9肖8码' AS channel, 20 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '六合联盟' AS plat, '奇迹九肖' AS channel, 21 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '独家' AS plat, '澳门夜明珠' AS channel, 22 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '17图库' AS plat, '习惯叶缘' AS channel, 23 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '17图库' AS plat, '私人气味' AS channel, 24 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '灵蛇网' AS plat, '半斤八两' AS channel, 25 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '大上海' AS plat, '心慌意乱' AS channel, 26 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '白小姐' AS plat, '公西柔是' AS channel, 27 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '独家' AS plat, '澳门铁粉' AS channel, 28 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '灵蛇网' AS plat, '亡在旦夕' AS channel, 29 AS sort_no UNION ALL
  SELECT '9肖-普通版01' AS sheet, '17图库' AS plat, '天然木马' AS channel, 30 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '17图库' AS plat, '线上晚餐' AS channel, 2 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '17图库' AS plat, '文化青春' AS channel, 3 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '17图库' AS plat, '孤芳自赏' AS channel, 4 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '张果老' AS plat, '生人勿近' AS channel, 5 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '抓码王' AS plat, '栩栩如生' AS channel, 6 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '红牛网' AS plat, '无错九肖王' AS channel, 7 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '17图库' AS plat, '陈旧道士' AS channel, 8 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '雷锋网' AS plat, '全网最精准' AS channel, 9 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '六合联盟' AS plat, '神准九肖' AS channel, 10 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '独家' AS plat, '六合彩论坛' AS channel, 11 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '大三巴' AS plat, '客似云来' AS channel, 12 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '金牛网' AS plat, '九肖30码' AS channel, 13 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '抓码王' AS plat, '悲天悯人' AS channel, 14 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '灵蛇网' AS plat, '福星高照' AS channel, 15 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '1588' AS plat, '美丽人生' AS channel, 16 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '抓马王' AS plat, '亡羊补牢' AS channel, 17 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '17图库' AS plat, '听海' AS channel, 18 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '六合宝典' AS plat, '解六合宝典' AS channel, 19 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '17图库' AS plat, '好奇乐曲' AS channel, 20 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '独家' AS plat, '澳门小鱼儿' AS channel, 21 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '铁算盘' AS plat, '七口八嘴' AS channel, 22 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '17图库' AS plat, '可怕项链' AS channel, 23 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '17图库' AS plat, '独特艾玛' AS channel, 24 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '17图库' AS plat, '奇怪火塘' AS channel, 25 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '1588' AS plat, '楼门口排' AS channel, 26 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '17图库' AS plat, '群情鼎沸' AS channel, 27 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, '17图库' AS plat, '热爱青春' AS channel, 28 AS sort_no UNION ALL
  SELECT '9肖-普通版02' AS sheet, 'AI智能网' AS plat, 'AI智能分析' AS channel, 29 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '独家' AS plat, '精准四肖' AS channel, 1 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '独家' AS plat, '天线宝宝' AS channel, 2 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '独家' AS plat, '救世观音' AS channel, 3 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '独家' AS plat, '报财神童' AS channel, 4 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '抓码王' AS plat, '纵横四肖' AS channel, 5 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '抓码王' AS plat, '恍然大悟' AS channel, 6 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '抓码王' AS plat, '悲喜交集' AS channel, 7 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '抓码王' AS plat, '一颦一笑' AS channel, 8 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '抓码王' AS plat, '苍劲有力' AS channel, 9 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '老奇人' AS plat, '四肖四码' AS channel, 10 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '老奇人' AS plat, '流水四肖' AS channel, 11 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '17图库' AS plat, '体贴石膏' AS channel, 12 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '17图库' AS plat, '奇怪晚餐' AS channel, 13 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '六合宝典' AS plat, '至圣先师' AS channel, 14 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '17图库' AS plat, '无双棒球' AS channel, 15 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '17图库' AS plat, '短发鸟儿' AS channel, 16 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '17图库' AS plat, '不幸公园' AS channel, 17 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '17图库' AS plat, '泼辣孔明' AS channel, 18 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '17图库' AS plat, '破旧协会' AS channel, 19 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '六合宝典' AS plat, '顺从强风' AS channel, 20 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '六合宝典' AS plat, '不远千里' AS channel, 21 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '六合宝典' AS plat, '年老色衰' AS channel, 22 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '六合宝典' AS plat, '步调一致' AS channel, 23 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '六合宝典' AS plat, '破旧月薪' AS channel, 24 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '六合宝典' AS plat, '仁义君子' AS channel, 25 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '澳门天空' AS plat, '杨进心水' AS channel, 26 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '17图库' AS plat, '害怕强尼' AS channel, 27 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '17图库' AS plat, '独特世代' AS channel, 28 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '17图库' AS plat, '唯一强风' AS channel, 29 AS sort_no UNION ALL
  SELECT '4肖6肖7肖' AS sheet, '17图库' AS plat, '瘦弱作品' AS channel, 30 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '抓码王' AS plat, '接踵而至' AS channel, 1 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '独家' AS plat, '兴趣部落' AS channel, 2 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '17图库' AS plat, '故弄玄虚' AS channel, 3 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '17图库' AS plat, '新鲜凯蒂' AS channel, 4 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '17图库' AS plat, '热爱水手' AS channel, 5 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '独家' AS plat, '精杀四肖' AS channel, 6 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '抓码王' AS plat, '不刊之论' AS channel, 7 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '金牛版' AS plat, '不伏烧埋' AS channel, 8 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '17图库' AS plat, '落下服装' AS channel, 9 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '17图库' AS plat, '强烈台北' AS channel, 10 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '17图库' AS plat, '专注恶梦' AS channel, 11 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '17图库' AS plat, '华丽地图' AS channel, 12 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '17图库' AS plat, '好奇学生' AS channel, 13 AS sort_no UNION ALL
  SELECT '其它预测' AS sheet, '17图库' AS plat, '室内安妾' AS channel, 14 AS sort_no
) v ON v.sheet = p.source_sheet AND v.plat = p.plat_name AND v.channel = p.plat_predict_name
SET p.plat_sort_no = v.sort_no
WHERE p.deleted_at IS NULL;

COMMIT;

-- 校验：按来源 sheet + 排序号输出
SELECT source_sheet, plat_sort_no, plat_name, plat_predict_name
FROM platform_info
WHERE deleted_at IS NULL
  AND source_sheet IN ('9肖-精选版','9肖-普通版01','9肖-普通版02','4肖6肖7肖','其它预测')
ORDER BY FIELD(source_sheet,'9肖-精选版','9肖-普通版01','9肖-普通版02','4肖6肖7肖','其它预测'),
         plat_sort_no IS NULL, plat_sort_no, id;

-- ============================================================
-- 以下为原 lottery_10：登录检查操作审计
-- 只新增审计表，不改现有账号/会话/日志表
-- ============================================================
CREATE TABLE IF NOT EXISTS `conf_user_action_log` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `operator_id` bigint unsigned DEFAULT NULL COMMENT '操作人 conf_user_account.id',
  `operator_username` varchar(50) NOT NULL DEFAULT '' COMMENT '操作人登录名快照',
  `target_user_id` bigint unsigned DEFAULT NULL COMMENT '被操作用户 id',
  `target_username` varchar(50) DEFAULT NULL COMMENT '被操作用户登录名快照',
  `action` varchar(32) NOT NULL COMMENT 'KICK_SESSION / UNLOCK / RESET_FAIL / CLEANUP',
  `detail` varchar(500) DEFAULT NULL COMMENT '动作详情',
  `ip` varchar(45) DEFAULT NULL COMMENT '操作人 IP',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_created` (`created_at`),
  KEY `idx_target` (`target_user_id`,`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='登录检查操作审计';

SELECT COUNT(*) AS table_exists FROM information_schema.TABLES
WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'conf_user_action_log';


-- ============================================================
-- 以下为原 lottery_17：登录检查 5 个页内 Tab 权限
-- 页面 code: config.loginCheck
-- Tab code: config.loginCheck.{overview|accounts|logs|sessions|audit}
-- 幂等：只补菜单定义和已有页面授权用户的 Tab 授权，不改其它权限
-- ============================================================
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('config.loginCheck.overview', 'config.loginCheck', '安全概览', NULL, 'tab', 10, 1, 0),
  ('config.loginCheck.accounts', 'config.loginCheck', '账号状态', NULL, 'tab', 20, 1, 0),
  ('config.loginCheck.logs',     'config.loginCheck', '登录日志', NULL, 'tab', 30, 1, 0),
  ('config.loginCheck.sessions', 'config.loginCheck', '在线会话', NULL, 'tab', 40, 1, 0),
  ('config.loginCheck.audit',    'config.loginCheck', '操作审计', NULL, 'tab', 50, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code`    = VALUES(`parent_code`),
  `title`          = VALUES(`title`),
  `path`           = VALUES(`path`),
  `menu_type`      = VALUES(`menu_type`),
  `sort_order`     = VALUES(`sort_order`),
  `status`         = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);

-- 已有 config.loginCheck 页面授权的用户，补齐 5 个 Tab 授权，避免升级后页面空白
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.`user_id`, t.`code`, NULL
FROM `conf_user_menu` um
JOIN `conf_menu` t
  ON t.`parent_code` = 'config.loginCheck'
 AND t.`menu_type` = 'tab'
 AND t.`status` = 1
WHERE um.`menu_code` = 'config.loginCheck';

SELECT `code`, `title`, `parent_code`, `menu_type`, `sort_order`, `status`
FROM `conf_menu`
WHERE `parent_code` = 'config.loginCheck'
ORDER BY `sort_order`, `code`;
