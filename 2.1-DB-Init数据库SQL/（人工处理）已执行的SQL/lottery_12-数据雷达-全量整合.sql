-- ============================================================
-- lottery_21 数据雷达全量整合（部署即当前配置状态）
-- 整合内容：
--   段A lottery_12：权限规则修正与系统授权 / 数据雷达一期（遗漏+连势）/
--        号码对照 / 平台栏目 URL 补录（原 12-15 整合版）
--   段B 信号灵敏度档位（conf_system_setting.insight_sensitivity = standard）
--   段C conf_insight_rule 规则组枚举扩展 + 18 条规则全量
--        （阈值/标签为 2026-11-20 当前生效配置：极冷70、断崖45、复合100 等）
--   段D 灵敏度档位边界（conf_system_setting.insight_grade_bounds）
--   段E 重点关注 8 个 Tab + 阈值设置 权限菜单（不默认授权）
-- 幂等：重复执行不破坏已保存配置（段C 会把规则同步到本文件所载配置值）。
-- ============================================================

-- ===================== 段A =====================
-- Run against an existing lottery database.

-- ===== lottery_12-权限规则修正与系统授权.sql =====
-- ============================================================
-- lottery_12 权限规则修正、系统授权与 HTML 导出
--
-- 1. 新增 conf_user_system_menu：系统权限的显式授权表
--    - conf_user_menu 只负责业务权限
--    - 业务页面后来变成 system 时，原 conf_user_menu 授权保留但被锁定
--    - 超管通过「系统授权」在这里单独授权系统页面/Tab/操作
-- 2. 修正首页看板为业务菜单（否则总览分组会对普通用户为空）
-- 3. 洗数据：按本地 platform_info 分类，回填线上为空的 source_sheet
--    - 只更新 NULL / 空字符串，不覆盖已有分类
-- 4. HTML 导出权限：为业务页面增加 <pageCode>.export action
--
-- 幂等：可重复执行。
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

CREATE TABLE IF NOT EXISTS `conf_user_system_menu` (
  `user_id` bigint unsigned NOT NULL COMMENT '被授权用户 conf_user_account.id',
  `menu_code` varchar(64) NOT NULL COMMENT '系统菜单/页面/Tab/操作 code',
  `created_by` bigint unsigned DEFAULT NULL COMMENT '授权操作人 conf_user_account.id',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`user_id`, `menu_code`),
  KEY `idx_menu_code` (`menu_code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='用户系统权限显式授权（仅超管可维护）';

-- 首页看板属于业务页面；总览分组需要它才不会对普通用户为空
UPDATE `conf_menu` SET `menu_scope` = 'business' WHERE `code` = 'dashboard.home';

SELECT `user_id`, `menu_code`, `created_by`, `created_at`
FROM `conf_user_system_menu`
ORDER BY `user_id`, `menu_code`;

-- ============================================================
-- 3. 洗数据：回填 platform_info.source_sheet
--    线上库来源 sheet 为空；本地库已分类。按平台类型 + 平台名称 + 栏目名称匹配，
--    只回填 NULL / 空字符串，不覆盖已有分类。
-- ============================================================
UPDATE platform_info p
JOIN (
  SELECT '9肖' AS plat_type, '123开奖' AS plat_name, '蝇营狗苟' AS plat_predict_name, '9肖-精选版' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '1588' AS plat_name, '独来独往' AS plat_predict_name, '9肖-精选版' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '1588' AS plat_name, '网红高手' AS plat_predict_name, '9肖-精选版' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '停止学生' AS plat_predict_name, '9肖-精选版' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '盐卤香灯' AS plat_predict_name, '9肖-精选版' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '六合联盟' AS plat_name, '神算九肖' AS plat_predict_name, '9肖-精选版' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '吕洞宾' AS plat_name, '诗情画意' AS plat_predict_name, '9肖-精选版' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '张果老' AS plat_name, '入骨思念' AS plat_predict_name, '9肖-精选版' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '独家' AS plat_name, '澳门闲情网' AS plat_predict_name, '9肖-精选版' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '独家' AS plat_name, '独家9肖' AS plat_predict_name, '9肖-精选版' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '123开奖' AS plat_name, '实力九肖' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '123开奖' AS plat_name, '红颜白发' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '123开奖' AS plat_name, '落荒而逃' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '123开奖' AS plat_name, '视同陌路' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '1588' AS plat_name, '无敌杀手' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '1588' AS plat_name, '风火佳人' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '8肖' AS plat_type, '17图库' AS plat_name, '习惯叶缘' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '停止武术' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '吉祥夏天' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '天然木马' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '害怕妈祖' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '年轻地图' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '相信八戒' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '私人气味' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '秋色宜人' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '错过火车' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, 'AI智能网' AS plat_name, 'AI无错九肖' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '六合联盟' AS plat_name, '奇迹九肖' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '六合联盟' AS plat_name, '并不遥远' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '大三巴' AS plat_name, '九肖中特' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '大上海' AS plat_name, '一肖一码' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '大上海' AS plat_name, '心慌意乱' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '抓马王' AS plat_name, '正弦定理' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '澳门关云' AS plat_name, '9肖8码' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '灵蛇网' AS plat_name, '九肖一码' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '灵蛇网' AS plat_name, '亡在旦夕' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '灵蛇网' AS plat_name, '半斤八两' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '独家' AS plat_name, '六合宝典站' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '独家' AS plat_name, '澳门夜明珠' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '独家' AS plat_name, '澳门铁粉' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '白小姐' AS plat_name, '公西柔是' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '金牛网' AS plat_name, '九肖十码' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '雷锋网' AS plat_name, '宝宝九肖' AS plat_predict_name, '9肖-普通版01' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '1588' AS plat_name, '楼门口排' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '1588' AS plat_name, '美丽人生' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '一丘之貉' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '可怕项链' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '听海' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '奇怪火塘' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '好奇乐曲' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '孤芳自赏' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '文化青春' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '热爱青春' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '独特艾玛' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '线上晚餐' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '群情鼎沸' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '17图库' AS plat_name, '陈旧道士' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, 'AI智能网' AS plat_name, 'AI智能分析' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '六合宝典' AS plat_name, '解六合宝典' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '六合联盟' AS plat_name, '最准九肖' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '六合联盟' AS plat_name, '神准九肖' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '大三巴' AS plat_name, '客似云来' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '张果老' AS plat_name, '生人勿近' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '抓码王' AS plat_name, '九肖一码' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '抓码王' AS plat_name, '悲天悯人' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '抓码王' AS plat_name, '栩栩如生' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '抓马王' AS plat_name, '亡羊补牢' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '灵蛇网' AS plat_name, '福星高照' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '独家' AS plat_name, '六合彩论坛' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '独家' AS plat_name, '澳门小鱼儿' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '红牛网' AS plat_name, '无错九肖王' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '金牛网' AS plat_name, '九肖30码' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '铁算盘' AS plat_name, '七口八嘴' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '铁算盘' AS plat_name, '害怕妈祖' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '铁算盘' AS plat_name, '幸福时光' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '9肖' AS plat_type, '雷锋网' AS plat_name, '全网最精准' AS plat_predict_name, '9肖-普通版02' AS source_sheet UNION ALL
  SELECT '7肖' AS plat_type, '17图库' AS plat_name, '不幸公园' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '17图库' AS plat_name, '优秀作画' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '17图库' AS plat_name, '体贴石膏' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '7肖' AS plat_type, '17图库' AS plat_name, '唯一强风' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '17图库' AS plat_name, '奇怪晚餐' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '7肖' AS plat_type, '17图库' AS plat_name, '害怕强尼' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '17图库' AS plat_name, '无双棒球' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '17图库' AS plat_name, '泼辣孔明' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '7肖' AS plat_type, '17图库' AS plat_name, '独特世代' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '7肖' AS plat_type, '17图库' AS plat_name, '瘦弱作品' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '17图库' AS plat_name, '短发鸟儿' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '17图库' AS plat_name, '破旧协会' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '六合宝典' AS plat_name, '不远千里' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '六合宝典' AS plat_name, '仁义君子' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '六合宝典' AS plat_name, '年老色衰' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '六合宝典' AS plat_name, '步调一致' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '六合宝典' AS plat_name, '破旧月薪' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '六合宝典' AS plat_name, '至圣先师' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '六合宝典' AS plat_name, '顺从强风' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '抓码王' AS plat_name, '一颦一笑' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '抓码王' AS plat_name, '恍然大悟' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '抓码王' AS plat_name, '悲喜交集' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '抓码王' AS plat_name, '纵横四肖' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '抓码王' AS plat_name, '苍劲有力' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '6肖' AS plat_type, '澳门天空' AS plat_name, '杨进心水' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '独家' AS plat_name, '天线宝宝' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '独家' AS plat_name, '报财神童' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '独家' AS plat_name, '救世观音' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '独家' AS plat_name, '精准四肖' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '老奇人' AS plat_name, '四肖四码' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '老奇人' AS plat_name, '流水四肖' AS plat_predict_name, '4肖6肖7肖' AS source_sheet UNION ALL
  SELECT '家野' AS plat_type, '17图库' AS plat_name, '专注恶梦' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '大小' AS plat_type, '17图库' AS plat_name, '华丽地图' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '大小' AS plat_type, '17图库' AS plat_name, '好奇学生' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '大小' AS plat_type, '17图库' AS plat_name, '室内安妾' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '家野' AS plat_type, '17图库' AS plat_name, '强烈台北' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '波色' AS plat_type, '17图库' AS plat_name, '故弄玄虚' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '波色' AS plat_type, '17图库' AS plat_name, '新鲜凯蒂' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '波色' AS plat_type, '17图库' AS plat_name, '热爱水手' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '家野' AS plat_type, '17图库' AS plat_name, '落下服装' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '2肖' AS plat_type, '抓码王' AS plat_name, '不刊之论' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '波色' AS plat_type, '抓码王' AS plat_name, '接踵而至' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '波色' AS plat_type, '独家' AS plat_name, '兴趣部落' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '4肖' AS plat_type, '独家' AS plat_name, '精杀四肖' AS plat_predict_name, '其它预测' AS source_sheet UNION ALL
  SELECT '2肖' AS plat_type, '金牛版' AS plat_name, '不伏烧埋' AS plat_predict_name, '其它预测' AS source_sheet
) v ON v.plat_type = p.plat_type
   AND v.plat_name = p.plat_name
   AND v.plat_predict_name = p.plat_predict_name
SET p.source_sheet = v.source_sheet
WHERE p.deleted_at IS NULL
  AND (p.source_sheet IS NULL OR TRIM(p.source_sheet) = '');

SELECT source_sheet, COUNT(*) AS n
FROM platform_info
WHERE deleted_at IS NULL
GROUP BY source_sheet
ORDER BY source_sheet;

-- 校验：仍然没有来源 sheet 的平台（线上如果有新增/改名，会在这里列出来）
SELECT plat_type, plat_name, plat_predict_name
FROM platform_info
WHERE deleted_at IS NULL
  AND (source_sheet IS NULL OR TRIM(source_sheet) = '')
ORDER BY plat_name, plat_predict_name;

-- ============================================================
-- 4. HTML 导出权限
-- 为每个导出页面增加 <pageCode>.export action，权限配置中显示在页面下。
-- 已有页面授权的用户会回填导出 action。
-- ============================================================
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `menu_scope`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('dashboard.home.export',      'dashboard.home',      '导出 HTML', NULL, 'action', 'business', 90, 1, 0),
  ('history.draws.export',       'history.draws',       '导出 HTML', NULL, 'action', 'business', 90, 1, 0),
  ('history.trend.export',       'history.trend',       '导出 HTML', NULL, 'action', 'business', 90, 1, 0),
  ('history.freq.export',        'history.freq',        '导出 HTML', NULL, 'action', 'business', 90, 1, 0),
  ('history.omission.export',    'history.omission',    '导出 HTML', NULL, 'action', 'business', 90, 1, 0),
  ('platform.extract.export',    'platform.extract',    '导出 HTML', NULL, 'action', 'business', 90, 1, 0),
  ('platform.quality.export',    'platform.quality',    '导出 HTML', NULL, 'action', 'business', 90, 1, 0),
  ('platform.monthly.export',    'platform.monthly',    '导出 HTML', NULL, 'action', 'business', 90, 1, 0),
  ('platform.rank.export',       'platform.rank',       '导出 HTML', NULL, 'action', 'business', 90, 1, 0),
  ('platform.focus.export',      'platform.focus',      '导出 HTML', NULL, 'action', 'business', 90, 1, 0),
  ('platform.view.export',       'platform.view',       '导出 HTML', NULL, 'action', 'business', 90, 1, 0),
  ('admin.predictions.export',   'admin.predictions',   '导出 HTML', NULL, 'action', 'business', 90, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code`    = VALUES(`parent_code`),
  `title`          = VALUES(`title`),
  `path`           = VALUES(`path`),
  `menu_type`      = VALUES(`menu_type`),
  `menu_scope`     = VALUES(`menu_scope`),
  `sort_order`     = VALUES(`sort_order`),
  `status`         = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);

-- 已有页面授权的用户补齐导出 action，避免升级后突然没有导出按钮
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.`user_id`, a.`code`, NULL
FROM `conf_user_menu` um
JOIN `conf_menu` a ON a.`parent_code` = um.`menu_code`
 AND a.`menu_type` = 'action'
 AND a.`status` = 1
 AND a.`code` LIKE '%.export';

SELECT `code`, `parent_code`, `title`, `menu_type`, `status`
FROM `conf_menu`
WHERE `code` LIKE '%.export'
ORDER BY `parent_code`, `code`;

-- ===== lottery_13-重点关注数据雷达.sql =====
-- ============================================================
-- lottery_13 重点关注（数据雷达）
--
-- 1. 新增 conf_insight_rule：可配置的遗漏/平台连势阈值
--    - 默认：号码/生肖/波色/头数/尾数/五行/大小/单双 遗漏 30 期
--    - 平台 25 连中、4 连断
--    - 已有阈值不会被重复执行重置
-- 2. 新增「总览 → 重点关注」菜单（/insights）
-- 3. 增加 HTML 导出操作权限，已有页面授权的用户自动补齐
--
-- 幂等：可重复执行。
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

CREATE TABLE IF NOT EXISTS `conf_insight_rule` (
  `id`          int unsigned NOT NULL AUTO_INCREMENT,
  `rule_key`    varchar(64) NOT NULL COMMENT '规则 key，如 omission.zodiac / streak.hit',
  `rule_group`  enum('omission','streak') NOT NULL COMMENT '规则组：遗漏 / 平台连势',
  `category`    varchar(32) DEFAULT NULL COMMENT '遗漏分类：number/zodiac/color/head/tail/wuxing/size/parity',
  `label`       varchar(50) NOT NULL COMMENT '展示名称',
  `threshold`   int unsigned NOT NULL DEFAULT 30 COMMENT '触发阈值（期）',
  `enabled`     tinyint unsigned NOT NULL DEFAULT 1 COMMENT '1=启用 0=停用',
  `sort_order`  smallint unsigned NOT NULL DEFAULT 0,
  `updated_by`  bigint unsigned DEFAULT NULL COMMENT '最后修改人 conf_user_account.id',
  `updated_at`  datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_insight_rule` (`rule_key`),
  KEY `idx_insight_group` (`rule_group`, `enabled`, `sort_order`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='重点关注阈值规则';

-- 只初始化缺失规则，不覆盖已调整的阈值/启停状态
INSERT IGNORE INTO `conf_insight_rule`
  (`rule_key`, `rule_group`, `category`, `label`, `threshold`, `enabled`, `sort_order`)
VALUES
  ('omission.number', 'omission', 'number', '号码遗漏', 30, 1, 10),
  ('omission.zodiac', 'omission', 'zodiac', '生肖遗漏', 30, 1, 20),
  ('omission.color',  'omission', 'color',  '波色遗漏', 30, 1, 30),
  ('omission.head',   'omission', 'head',   '头数遗漏', 30, 1, 40),
  ('omission.tail',   'omission', 'tail',   '尾数遗漏', 30, 1, 50),
  ('omission.wuxing', 'omission', 'wuxing', '五行遗漏', 30, 1, 60),
  ('omission.size',   'omission', 'size',   '大小遗漏', 30, 1, 70),
  ('omission.parity', 'omission', 'parity', '单双遗漏', 30, 1, 80),
  ('streak.hit',      'streak',   NULL,     '平台连中', 25, 1, 90),
  ('streak.miss',     'streak',   NULL,     '平台连断', 4,  1, 100);

-- 菜单：总览 → 重点关注；不默认写 conf_user_menu
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `menu_scope`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('overview.insights', 'group.overview', '重点关注', '/insights', 'item', 'business', 20, 1, 1),
  ('overview.insights.export', 'overview.insights', '导出 HTML', NULL, 'action', 'business', 90, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code`    = VALUES(`parent_code`),
  `title`          = VALUES(`title`),
  `path`           = VALUES(`path`),
  `menu_type`      = VALUES(`menu_type`),
  `menu_scope`     = VALUES(`menu_scope`),
  `sort_order`     = VALUES(`sort_order`),
  `status`         = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);

-- 已有页面授权的用户补齐导出 action
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.`user_id`, 'overview.insights.export', NULL
FROM `conf_user_menu` um
WHERE um.`menu_code` = 'overview.insights';

SELECT `rule_key`, `label`, `threshold`, `enabled`, `sort_order`
FROM `conf_insight_rule`
ORDER BY `sort_order`, `id`;

SELECT `code`, `parent_code`, `title`, `path`, `menu_type`, `menu_scope`, `sort_order`, `status`
FROM `conf_menu`
WHERE `code` IN ('overview.insights', 'overview.insights.export')
ORDER BY `sort_order`, `code`;

-- ===== lottery_14-号码对照落库.sql =====
-- ============================================================
-- lottery_14 号码 · 波色 · 生肖对照落库
--
-- 数据来源：1.3-逻辑整理记录/波色号码对照表.xlsx
-- 范围：2020-2043 共 24 个农历年，每年 49 个号码，共 1176 行
-- 规则：1、13、25、37、49 属于当年生肖（当年生肖 5 码，其余 4 码）
--       波色按固定号码表，红/蓝，其余绿
--
-- 幂等：可重复执行；已存在的年份/号码会同步生肖和波色
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

CREATE TABLE IF NOT EXISTS `conf_number_map` (
  `lunar_year` smallint unsigned NOT NULL COMMENT '农历年',
  `num` tinyint unsigned NOT NULL COMMENT '号码 1-49',
  `zodiac` char(1) NOT NULL COMMENT '生肖',
  `color` char(1) NOT NULL COMMENT '波色：红/蓝/绿',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`lunar_year`, `num`),
  KEY `idx_year_zodiac` (`lunar_year`, `zodiac`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='号码-波色-生肖对照（按农历年）';

INSERT INTO `conf_number_map` (`lunar_year`, `num`, `zodiac`, `color`) VALUES
  (2020, 1, '鼠', '红'),
  (2020, 2, '猪', '红'),
  (2020, 3, '狗', '蓝'),
  (2020, 4, '鸡', '蓝'),
  (2020, 5, '猴', '绿'),
  (2020, 6, '羊', '绿'),
  (2020, 7, '马', '红'),
  (2020, 8, '蛇', '红'),
  (2020, 9, '龙', '蓝'),
  (2020, 10, '兔', '蓝'),
  (2020, 11, '虎', '绿'),
  (2020, 12, '牛', '红'),
  (2020, 13, '鼠', '红'),
  (2020, 14, '猪', '蓝'),
  (2020, 15, '狗', '蓝'),
  (2020, 16, '鸡', '绿'),
  (2020, 17, '猴', '绿'),
  (2020, 18, '羊', '红'),
  (2020, 19, '马', '红'),
  (2020, 20, '蛇', '蓝'),
  (2020, 21, '龙', '绿'),
  (2020, 22, '兔', '绿'),
  (2020, 23, '虎', '红'),
  (2020, 24, '牛', '红'),
  (2020, 25, '鼠', '蓝'),
  (2020, 26, '猪', '蓝'),
  (2020, 27, '狗', '绿'),
  (2020, 28, '鸡', '绿'),
  (2020, 29, '猴', '红'),
  (2020, 30, '羊', '红'),
  (2020, 31, '马', '蓝'),
  (2020, 32, '蛇', '绿'),
  (2020, 33, '龙', '绿'),
  (2020, 34, '兔', '红'),
  (2020, 35, '虎', '红'),
  (2020, 36, '牛', '蓝'),
  (2020, 37, '鼠', '蓝'),
  (2020, 38, '猪', '绿'),
  (2020, 39, '狗', '绿'),
  (2020, 40, '鸡', '红'),
  (2020, 41, '猴', '蓝'),
  (2020, 42, '羊', '蓝'),
  (2020, 43, '马', '绿'),
  (2020, 44, '蛇', '绿'),
  (2020, 45, '龙', '红'),
  (2020, 46, '兔', '红'),
  (2020, 47, '虎', '蓝'),
  (2020, 48, '牛', '蓝'),
  (2020, 49, '鼠', '绿'),
  (2021, 1, '牛', '红'),
  (2021, 2, '鼠', '红'),
  (2021, 3, '猪', '蓝'),
  (2021, 4, '狗', '蓝'),
  (2021, 5, '鸡', '绿'),
  (2021, 6, '猴', '绿'),
  (2021, 7, '羊', '红'),
  (2021, 8, '马', '红'),
  (2021, 9, '蛇', '蓝'),
  (2021, 10, '龙', '蓝'),
  (2021, 11, '兔', '绿'),
  (2021, 12, '虎', '红'),
  (2021, 13, '牛', '红'),
  (2021, 14, '鼠', '蓝'),
  (2021, 15, '猪', '蓝'),
  (2021, 16, '狗', '绿'),
  (2021, 17, '鸡', '绿'),
  (2021, 18, '猴', '红'),
  (2021, 19, '羊', '红'),
  (2021, 20, '马', '蓝'),
  (2021, 21, '蛇', '绿'),
  (2021, 22, '龙', '绿'),
  (2021, 23, '兔', '红'),
  (2021, 24, '虎', '红'),
  (2021, 25, '牛', '蓝'),
  (2021, 26, '鼠', '蓝'),
  (2021, 27, '猪', '绿'),
  (2021, 28, '狗', '绿'),
  (2021, 29, '鸡', '红'),
  (2021, 30, '猴', '红'),
  (2021, 31, '羊', '蓝'),
  (2021, 32, '马', '绿'),
  (2021, 33, '蛇', '绿'),
  (2021, 34, '龙', '红'),
  (2021, 35, '兔', '红'),
  (2021, 36, '虎', '蓝'),
  (2021, 37, '牛', '蓝'),
  (2021, 38, '鼠', '绿'),
  (2021, 39, '猪', '绿'),
  (2021, 40, '狗', '红'),
  (2021, 41, '鸡', '蓝'),
  (2021, 42, '猴', '蓝'),
  (2021, 43, '羊', '绿'),
  (2021, 44, '马', '绿'),
  (2021, 45, '蛇', '红'),
  (2021, 46, '龙', '红'),
  (2021, 47, '兔', '蓝'),
  (2021, 48, '虎', '蓝'),
  (2021, 49, '牛', '绿'),
  (2022, 1, '虎', '红'),
  (2022, 2, '牛', '红'),
  (2022, 3, '鼠', '蓝'),
  (2022, 4, '猪', '蓝'),
  (2022, 5, '狗', '绿'),
  (2022, 6, '鸡', '绿'),
  (2022, 7, '猴', '红'),
  (2022, 8, '羊', '红'),
  (2022, 9, '马', '蓝'),
  (2022, 10, '蛇', '蓝'),
  (2022, 11, '龙', '绿'),
  (2022, 12, '兔', '红'),
  (2022, 13, '虎', '红'),
  (2022, 14, '牛', '蓝'),
  (2022, 15, '鼠', '蓝'),
  (2022, 16, '猪', '绿'),
  (2022, 17, '狗', '绿'),
  (2022, 18, '鸡', '红'),
  (2022, 19, '猴', '红'),
  (2022, 20, '羊', '蓝'),
  (2022, 21, '马', '绿'),
  (2022, 22, '蛇', '绿'),
  (2022, 23, '龙', '红'),
  (2022, 24, '兔', '红'),
  (2022, 25, '虎', '蓝'),
  (2022, 26, '牛', '蓝'),
  (2022, 27, '鼠', '绿'),
  (2022, 28, '猪', '绿'),
  (2022, 29, '狗', '红'),
  (2022, 30, '鸡', '红'),
  (2022, 31, '猴', '蓝'),
  (2022, 32, '羊', '绿'),
  (2022, 33, '马', '绿'),
  (2022, 34, '蛇', '红'),
  (2022, 35, '龙', '红'),
  (2022, 36, '兔', '蓝'),
  (2022, 37, '虎', '蓝'),
  (2022, 38, '牛', '绿'),
  (2022, 39, '鼠', '绿'),
  (2022, 40, '猪', '红'),
  (2022, 41, '狗', '蓝'),
  (2022, 42, '鸡', '蓝'),
  (2022, 43, '猴', '绿'),
  (2022, 44, '羊', '绿'),
  (2022, 45, '马', '红'),
  (2022, 46, '蛇', '红'),
  (2022, 47, '龙', '蓝'),
  (2022, 48, '兔', '蓝'),
  (2022, 49, '虎', '绿'),
  (2023, 1, '兔', '红'),
  (2023, 2, '虎', '红'),
  (2023, 3, '牛', '蓝'),
  (2023, 4, '鼠', '蓝'),
  (2023, 5, '猪', '绿'),
  (2023, 6, '狗', '绿'),
  (2023, 7, '鸡', '红'),
  (2023, 8, '猴', '红'),
  (2023, 9, '羊', '蓝'),
  (2023, 10, '马', '蓝'),
  (2023, 11, '蛇', '绿'),
  (2023, 12, '龙', '红'),
  (2023, 13, '兔', '红'),
  (2023, 14, '虎', '蓝'),
  (2023, 15, '牛', '蓝'),
  (2023, 16, '鼠', '绿'),
  (2023, 17, '猪', '绿'),
  (2023, 18, '狗', '红'),
  (2023, 19, '鸡', '红'),
  (2023, 20, '猴', '蓝'),
  (2023, 21, '羊', '绿'),
  (2023, 22, '马', '绿'),
  (2023, 23, '蛇', '红'),
  (2023, 24, '龙', '红'),
  (2023, 25, '兔', '蓝'),
  (2023, 26, '虎', '蓝'),
  (2023, 27, '牛', '绿'),
  (2023, 28, '鼠', '绿'),
  (2023, 29, '猪', '红'),
  (2023, 30, '狗', '红'),
  (2023, 31, '鸡', '蓝'),
  (2023, 32, '猴', '绿'),
  (2023, 33, '羊', '绿'),
  (2023, 34, '马', '红'),
  (2023, 35, '蛇', '红'),
  (2023, 36, '龙', '蓝'),
  (2023, 37, '兔', '蓝'),
  (2023, 38, '虎', '绿'),
  (2023, 39, '牛', '绿'),
  (2023, 40, '鼠', '红'),
  (2023, 41, '猪', '蓝'),
  (2023, 42, '狗', '蓝'),
  (2023, 43, '鸡', '绿'),
  (2023, 44, '猴', '绿'),
  (2023, 45, '羊', '红'),
  (2023, 46, '马', '红'),
  (2023, 47, '蛇', '蓝'),
  (2023, 48, '龙', '蓝'),
  (2023, 49, '兔', '绿'),
  (2024, 1, '龙', '红'),
  (2024, 2, '兔', '红'),
  (2024, 3, '虎', '蓝'),
  (2024, 4, '牛', '蓝'),
  (2024, 5, '鼠', '绿'),
  (2024, 6, '猪', '绿'),
  (2024, 7, '狗', '红'),
  (2024, 8, '鸡', '红'),
  (2024, 9, '猴', '蓝'),
  (2024, 10, '羊', '蓝'),
  (2024, 11, '马', '绿'),
  (2024, 12, '蛇', '红'),
  (2024, 13, '龙', '红'),
  (2024, 14, '兔', '蓝'),
  (2024, 15, '虎', '蓝'),
  (2024, 16, '牛', '绿'),
  (2024, 17, '鼠', '绿'),
  (2024, 18, '猪', '红'),
  (2024, 19, '狗', '红'),
  (2024, 20, '鸡', '蓝'),
  (2024, 21, '猴', '绿'),
  (2024, 22, '羊', '绿'),
  (2024, 23, '马', '红'),
  (2024, 24, '蛇', '红'),
  (2024, 25, '龙', '蓝'),
  (2024, 26, '兔', '蓝'),
  (2024, 27, '虎', '绿'),
  (2024, 28, '牛', '绿'),
  (2024, 29, '鼠', '红'),
  (2024, 30, '猪', '红'),
  (2024, 31, '狗', '蓝'),
  (2024, 32, '鸡', '绿'),
  (2024, 33, '猴', '绿'),
  (2024, 34, '羊', '红'),
  (2024, 35, '马', '红'),
  (2024, 36, '蛇', '蓝'),
  (2024, 37, '龙', '蓝'),
  (2024, 38, '兔', '绿'),
  (2024, 39, '虎', '绿'),
  (2024, 40, '牛', '红'),
  (2024, 41, '鼠', '蓝'),
  (2024, 42, '猪', '蓝'),
  (2024, 43, '狗', '绿'),
  (2024, 44, '鸡', '绿'),
  (2024, 45, '猴', '红'),
  (2024, 46, '羊', '红'),
  (2024, 47, '马', '蓝'),
  (2024, 48, '蛇', '蓝'),
  (2024, 49, '龙', '绿'),
  (2025, 1, '蛇', '红'),
  (2025, 2, '龙', '红'),
  (2025, 3, '兔', '蓝'),
  (2025, 4, '虎', '蓝'),
  (2025, 5, '牛', '绿'),
  (2025, 6, '鼠', '绿'),
  (2025, 7, '猪', '红'),
  (2025, 8, '狗', '红'),
  (2025, 9, '鸡', '蓝'),
  (2025, 10, '猴', '蓝'),
  (2025, 11, '羊', '绿'),
  (2025, 12, '马', '红'),
  (2025, 13, '蛇', '红'),
  (2025, 14, '龙', '蓝'),
  (2025, 15, '兔', '蓝'),
  (2025, 16, '虎', '绿'),
  (2025, 17, '牛', '绿'),
  (2025, 18, '鼠', '红'),
  (2025, 19, '猪', '红'),
  (2025, 20, '狗', '蓝'),
  (2025, 21, '鸡', '绿'),
  (2025, 22, '猴', '绿'),
  (2025, 23, '羊', '红'),
  (2025, 24, '马', '红'),
  (2025, 25, '蛇', '蓝'),
  (2025, 26, '龙', '蓝'),
  (2025, 27, '兔', '绿'),
  (2025, 28, '虎', '绿'),
  (2025, 29, '牛', '红'),
  (2025, 30, '鼠', '红'),
  (2025, 31, '猪', '蓝'),
  (2025, 32, '狗', '绿'),
  (2025, 33, '鸡', '绿'),
  (2025, 34, '猴', '红'),
  (2025, 35, '羊', '红'),
  (2025, 36, '马', '蓝'),
  (2025, 37, '蛇', '蓝'),
  (2025, 38, '龙', '绿'),
  (2025, 39, '兔', '绿'),
  (2025, 40, '虎', '红'),
  (2025, 41, '牛', '蓝'),
  (2025, 42, '鼠', '蓝'),
  (2025, 43, '猪', '绿'),
  (2025, 44, '狗', '绿'),
  (2025, 45, '鸡', '红'),
  (2025, 46, '猴', '红'),
  (2025, 47, '羊', '蓝'),
  (2025, 48, '马', '蓝'),
  (2025, 49, '蛇', '绿'),
  (2026, 1, '马', '红'),
  (2026, 2, '蛇', '红'),
  (2026, 3, '龙', '蓝'),
  (2026, 4, '兔', '蓝'),
  (2026, 5, '虎', '绿'),
  (2026, 6, '牛', '绿'),
  (2026, 7, '鼠', '红'),
  (2026, 8, '猪', '红'),
  (2026, 9, '狗', '蓝'),
  (2026, 10, '鸡', '蓝'),
  (2026, 11, '猴', '绿'),
  (2026, 12, '羊', '红'),
  (2026, 13, '马', '红'),
  (2026, 14, '蛇', '蓝'),
  (2026, 15, '龙', '蓝'),
  (2026, 16, '兔', '绿'),
  (2026, 17, '虎', '绿'),
  (2026, 18, '牛', '红'),
  (2026, 19, '鼠', '红'),
  (2026, 20, '猪', '蓝'),
  (2026, 21, '狗', '绿'),
  (2026, 22, '鸡', '绿'),
  (2026, 23, '猴', '红'),
  (2026, 24, '羊', '红'),
  (2026, 25, '马', '蓝'),
  (2026, 26, '蛇', '蓝'),
  (2026, 27, '龙', '绿'),
  (2026, 28, '兔', '绿'),
  (2026, 29, '虎', '红'),
  (2026, 30, '牛', '红'),
  (2026, 31, '鼠', '蓝'),
  (2026, 32, '猪', '绿'),
  (2026, 33, '狗', '绿'),
  (2026, 34, '鸡', '红'),
  (2026, 35, '猴', '红'),
  (2026, 36, '羊', '蓝'),
  (2026, 37, '马', '蓝'),
  (2026, 38, '蛇', '绿'),
  (2026, 39, '龙', '绿'),
  (2026, 40, '兔', '红'),
  (2026, 41, '虎', '蓝'),
  (2026, 42, '牛', '蓝'),
  (2026, 43, '鼠', '绿'),
  (2026, 44, '猪', '绿'),
  (2026, 45, '狗', '红'),
  (2026, 46, '鸡', '红'),
  (2026, 47, '猴', '蓝'),
  (2026, 48, '羊', '蓝'),
  (2026, 49, '马', '绿'),
  (2027, 1, '羊', '红'),
  (2027, 2, '马', '红'),
  (2027, 3, '蛇', '蓝'),
  (2027, 4, '龙', '蓝'),
  (2027, 5, '兔', '绿'),
  (2027, 6, '虎', '绿'),
  (2027, 7, '牛', '红'),
  (2027, 8, '鼠', '红'),
  (2027, 9, '猪', '蓝'),
  (2027, 10, '狗', '蓝'),
  (2027, 11, '鸡', '绿'),
  (2027, 12, '猴', '红'),
  (2027, 13, '羊', '红'),
  (2027, 14, '马', '蓝'),
  (2027, 15, '蛇', '蓝'),
  (2027, 16, '龙', '绿'),
  (2027, 17, '兔', '绿'),
  (2027, 18, '虎', '红'),
  (2027, 19, '牛', '红'),
  (2027, 20, '鼠', '蓝'),
  (2027, 21, '猪', '绿'),
  (2027, 22, '狗', '绿'),
  (2027, 23, '鸡', '红'),
  (2027, 24, '猴', '红'),
  (2027, 25, '羊', '蓝'),
  (2027, 26, '马', '蓝'),
  (2027, 27, '蛇', '绿'),
  (2027, 28, '龙', '绿'),
  (2027, 29, '兔', '红'),
  (2027, 30, '虎', '红'),
  (2027, 31, '牛', '蓝'),
  (2027, 32, '鼠', '绿'),
  (2027, 33, '猪', '绿'),
  (2027, 34, '狗', '红'),
  (2027, 35, '鸡', '红'),
  (2027, 36, '猴', '蓝'),
  (2027, 37, '羊', '蓝'),
  (2027, 38, '马', '绿'),
  (2027, 39, '蛇', '绿'),
  (2027, 40, '龙', '红'),
  (2027, 41, '兔', '蓝'),
  (2027, 42, '虎', '蓝'),
  (2027, 43, '牛', '绿'),
  (2027, 44, '鼠', '绿'),
  (2027, 45, '猪', '红'),
  (2027, 46, '狗', '红'),
  (2027, 47, '鸡', '蓝'),
  (2027, 48, '猴', '蓝'),
  (2027, 49, '羊', '绿'),
  (2028, 1, '猴', '红'),
  (2028, 2, '羊', '红'),
  (2028, 3, '马', '蓝'),
  (2028, 4, '蛇', '蓝'),
  (2028, 5, '龙', '绿'),
  (2028, 6, '兔', '绿'),
  (2028, 7, '虎', '红'),
  (2028, 8, '牛', '红'),
  (2028, 9, '鼠', '蓝'),
  (2028, 10, '猪', '蓝'),
  (2028, 11, '狗', '绿'),
  (2028, 12, '鸡', '红'),
  (2028, 13, '猴', '红'),
  (2028, 14, '羊', '蓝'),
  (2028, 15, '马', '蓝'),
  (2028, 16, '蛇', '绿'),
  (2028, 17, '龙', '绿'),
  (2028, 18, '兔', '红'),
  (2028, 19, '虎', '红'),
  (2028, 20, '牛', '蓝'),
  (2028, 21, '鼠', '绿'),
  (2028, 22, '猪', '绿'),
  (2028, 23, '狗', '红'),
  (2028, 24, '鸡', '红'),
  (2028, 25, '猴', '蓝'),
  (2028, 26, '羊', '蓝'),
  (2028, 27, '马', '绿'),
  (2028, 28, '蛇', '绿'),
  (2028, 29, '龙', '红'),
  (2028, 30, '兔', '红'),
  (2028, 31, '虎', '蓝'),
  (2028, 32, '牛', '绿'),
  (2028, 33, '鼠', '绿'),
  (2028, 34, '猪', '红'),
  (2028, 35, '狗', '红'),
  (2028, 36, '鸡', '蓝'),
  (2028, 37, '猴', '蓝'),
  (2028, 38, '羊', '绿'),
  (2028, 39, '马', '绿'),
  (2028, 40, '蛇', '红'),
  (2028, 41, '龙', '蓝'),
  (2028, 42, '兔', '蓝'),
  (2028, 43, '虎', '绿'),
  (2028, 44, '牛', '绿'),
  (2028, 45, '鼠', '红'),
  (2028, 46, '猪', '红'),
  (2028, 47, '狗', '蓝'),
  (2028, 48, '鸡', '蓝'),
  (2028, 49, '猴', '绿'),
  (2029, 1, '鸡', '红'),
  (2029, 2, '猴', '红'),
  (2029, 3, '羊', '蓝'),
  (2029, 4, '马', '蓝'),
  (2029, 5, '蛇', '绿'),
  (2029, 6, '龙', '绿'),
  (2029, 7, '兔', '红'),
  (2029, 8, '虎', '红'),
  (2029, 9, '牛', '蓝'),
  (2029, 10, '鼠', '蓝'),
  (2029, 11, '猪', '绿'),
  (2029, 12, '狗', '红'),
  (2029, 13, '鸡', '红'),
  (2029, 14, '猴', '蓝'),
  (2029, 15, '羊', '蓝'),
  (2029, 16, '马', '绿'),
  (2029, 17, '蛇', '绿'),
  (2029, 18, '龙', '红'),
  (2029, 19, '兔', '红'),
  (2029, 20, '虎', '蓝'),
  (2029, 21, '牛', '绿'),
  (2029, 22, '鼠', '绿'),
  (2029, 23, '猪', '红'),
  (2029, 24, '狗', '红'),
  (2029, 25, '鸡', '蓝'),
  (2029, 26, '猴', '蓝'),
  (2029, 27, '羊', '绿'),
  (2029, 28, '马', '绿'),
  (2029, 29, '蛇', '红'),
  (2029, 30, '龙', '红'),
  (2029, 31, '兔', '蓝'),
  (2029, 32, '虎', '绿'),
  (2029, 33, '牛', '绿'),
  (2029, 34, '鼠', '红'),
  (2029, 35, '猪', '红'),
  (2029, 36, '狗', '蓝'),
  (2029, 37, '鸡', '蓝'),
  (2029, 38, '猴', '绿'),
  (2029, 39, '羊', '绿'),
  (2029, 40, '马', '红'),
  (2029, 41, '蛇', '蓝'),
  (2029, 42, '龙', '蓝'),
  (2029, 43, '兔', '绿'),
  (2029, 44, '虎', '绿'),
  (2029, 45, '牛', '红'),
  (2029, 46, '鼠', '红'),
  (2029, 47, '猪', '蓝'),
  (2029, 48, '狗', '蓝'),
  (2029, 49, '鸡', '绿'),
  (2030, 1, '狗', '红'),
  (2030, 2, '鸡', '红'),
  (2030, 3, '猴', '蓝'),
  (2030, 4, '羊', '蓝'),
  (2030, 5, '马', '绿'),
  (2030, 6, '蛇', '绿'),
  (2030, 7, '龙', '红'),
  (2030, 8, '兔', '红'),
  (2030, 9, '虎', '蓝'),
  (2030, 10, '牛', '蓝'),
  (2030, 11, '鼠', '绿'),
  (2030, 12, '猪', '红'),
  (2030, 13, '狗', '红'),
  (2030, 14, '鸡', '蓝'),
  (2030, 15, '猴', '蓝'),
  (2030, 16, '羊', '绿'),
  (2030, 17, '马', '绿'),
  (2030, 18, '蛇', '红'),
  (2030, 19, '龙', '红'),
  (2030, 20, '兔', '蓝'),
  (2030, 21, '虎', '绿'),
  (2030, 22, '牛', '绿'),
  (2030, 23, '鼠', '红'),
  (2030, 24, '猪', '红'),
  (2030, 25, '狗', '蓝'),
  (2030, 26, '鸡', '蓝'),
  (2030, 27, '猴', '绿'),
  (2030, 28, '羊', '绿'),
  (2030, 29, '马', '红'),
  (2030, 30, '蛇', '红'),
  (2030, 31, '龙', '蓝'),
  (2030, 32, '兔', '绿'),
  (2030, 33, '虎', '绿'),
  (2030, 34, '牛', '红'),
  (2030, 35, '鼠', '红'),
  (2030, 36, '猪', '蓝'),
  (2030, 37, '狗', '蓝'),
  (2030, 38, '鸡', '绿'),
  (2030, 39, '猴', '绿'),
  (2030, 40, '羊', '红'),
  (2030, 41, '马', '蓝'),
  (2030, 42, '蛇', '蓝'),
  (2030, 43, '龙', '绿'),
  (2030, 44, '兔', '绿'),
  (2030, 45, '虎', '红'),
  (2030, 46, '牛', '红'),
  (2030, 47, '鼠', '蓝'),
  (2030, 48, '猪', '蓝'),
  (2030, 49, '狗', '绿'),
  (2031, 1, '猪', '红'),
  (2031, 2, '狗', '红'),
  (2031, 3, '鸡', '蓝'),
  (2031, 4, '猴', '蓝'),
  (2031, 5, '羊', '绿'),
  (2031, 6, '马', '绿'),
  (2031, 7, '蛇', '红'),
  (2031, 8, '龙', '红'),
  (2031, 9, '兔', '蓝'),
  (2031, 10, '虎', '蓝'),
  (2031, 11, '牛', '绿'),
  (2031, 12, '鼠', '红'),
  (2031, 13, '猪', '红'),
  (2031, 14, '狗', '蓝'),
  (2031, 15, '鸡', '蓝'),
  (2031, 16, '猴', '绿'),
  (2031, 17, '羊', '绿'),
  (2031, 18, '马', '红'),
  (2031, 19, '蛇', '红'),
  (2031, 20, '龙', '蓝'),
  (2031, 21, '兔', '绿'),
  (2031, 22, '虎', '绿'),
  (2031, 23, '牛', '红'),
  (2031, 24, '鼠', '红'),
  (2031, 25, '猪', '蓝'),
  (2031, 26, '狗', '蓝'),
  (2031, 27, '鸡', '绿'),
  (2031, 28, '猴', '绿'),
  (2031, 29, '羊', '红'),
  (2031, 30, '马', '红'),
  (2031, 31, '蛇', '蓝'),
  (2031, 32, '龙', '绿'),
  (2031, 33, '兔', '绿'),
  (2031, 34, '虎', '红'),
  (2031, 35, '牛', '红'),
  (2031, 36, '鼠', '蓝'),
  (2031, 37, '猪', '蓝'),
  (2031, 38, '狗', '绿'),
  (2031, 39, '鸡', '绿'),
  (2031, 40, '猴', '红'),
  (2031, 41, '羊', '蓝'),
  (2031, 42, '马', '蓝'),
  (2031, 43, '蛇', '绿'),
  (2031, 44, '龙', '绿'),
  (2031, 45, '兔', '红'),
  (2031, 46, '虎', '红'),
  (2031, 47, '牛', '蓝'),
  (2031, 48, '鼠', '蓝'),
  (2031, 49, '猪', '绿'),
  (2032, 1, '鼠', '红'),
  (2032, 2, '猪', '红'),
  (2032, 3, '狗', '蓝'),
  (2032, 4, '鸡', '蓝'),
  (2032, 5, '猴', '绿'),
  (2032, 6, '羊', '绿'),
  (2032, 7, '马', '红'),
  (2032, 8, '蛇', '红'),
  (2032, 9, '龙', '蓝'),
  (2032, 10, '兔', '蓝'),
  (2032, 11, '虎', '绿'),
  (2032, 12, '牛', '红'),
  (2032, 13, '鼠', '红'),
  (2032, 14, '猪', '蓝'),
  (2032, 15, '狗', '蓝'),
  (2032, 16, '鸡', '绿'),
  (2032, 17, '猴', '绿'),
  (2032, 18, '羊', '红'),
  (2032, 19, '马', '红'),
  (2032, 20, '蛇', '蓝'),
  (2032, 21, '龙', '绿'),
  (2032, 22, '兔', '绿'),
  (2032, 23, '虎', '红'),
  (2032, 24, '牛', '红'),
  (2032, 25, '鼠', '蓝'),
  (2032, 26, '猪', '蓝'),
  (2032, 27, '狗', '绿'),
  (2032, 28, '鸡', '绿'),
  (2032, 29, '猴', '红'),
  (2032, 30, '羊', '红'),
  (2032, 31, '马', '蓝'),
  (2032, 32, '蛇', '绿'),
  (2032, 33, '龙', '绿'),
  (2032, 34, '兔', '红'),
  (2032, 35, '虎', '红'),
  (2032, 36, '牛', '蓝'),
  (2032, 37, '鼠', '蓝'),
  (2032, 38, '猪', '绿'),
  (2032, 39, '狗', '绿'),
  (2032, 40, '鸡', '红'),
  (2032, 41, '猴', '蓝'),
  (2032, 42, '羊', '蓝'),
  (2032, 43, '马', '绿'),
  (2032, 44, '蛇', '绿'),
  (2032, 45, '龙', '红'),
  (2032, 46, '兔', '红'),
  (2032, 47, '虎', '蓝'),
  (2032, 48, '牛', '蓝'),
  (2032, 49, '鼠', '绿'),
  (2033, 1, '牛', '红'),
  (2033, 2, '鼠', '红'),
  (2033, 3, '猪', '蓝'),
  (2033, 4, '狗', '蓝'),
  (2033, 5, '鸡', '绿'),
  (2033, 6, '猴', '绿'),
  (2033, 7, '羊', '红'),
  (2033, 8, '马', '红'),
  (2033, 9, '蛇', '蓝'),
  (2033, 10, '龙', '蓝'),
  (2033, 11, '兔', '绿'),
  (2033, 12, '虎', '红'),
  (2033, 13, '牛', '红'),
  (2033, 14, '鼠', '蓝'),
  (2033, 15, '猪', '蓝'),
  (2033, 16, '狗', '绿'),
  (2033, 17, '鸡', '绿'),
  (2033, 18, '猴', '红'),
  (2033, 19, '羊', '红'),
  (2033, 20, '马', '蓝'),
  (2033, 21, '蛇', '绿'),
  (2033, 22, '龙', '绿'),
  (2033, 23, '兔', '红'),
  (2033, 24, '虎', '红'),
  (2033, 25, '牛', '蓝'),
  (2033, 26, '鼠', '蓝'),
  (2033, 27, '猪', '绿'),
  (2033, 28, '狗', '绿'),
  (2033, 29, '鸡', '红'),
  (2033, 30, '猴', '红'),
  (2033, 31, '羊', '蓝'),
  (2033, 32, '马', '绿'),
  (2033, 33, '蛇', '绿'),
  (2033, 34, '龙', '红'),
  (2033, 35, '兔', '红'),
  (2033, 36, '虎', '蓝'),
  (2033, 37, '牛', '蓝'),
  (2033, 38, '鼠', '绿'),
  (2033, 39, '猪', '绿'),
  (2033, 40, '狗', '红'),
  (2033, 41, '鸡', '蓝'),
  (2033, 42, '猴', '蓝'),
  (2033, 43, '羊', '绿'),
  (2033, 44, '马', '绿'),
  (2033, 45, '蛇', '红'),
  (2033, 46, '龙', '红'),
  (2033, 47, '兔', '蓝'),
  (2033, 48, '虎', '蓝'),
  (2033, 49, '牛', '绿'),
  (2034, 1, '虎', '红'),
  (2034, 2, '牛', '红'),
  (2034, 3, '鼠', '蓝'),
  (2034, 4, '猪', '蓝'),
  (2034, 5, '狗', '绿'),
  (2034, 6, '鸡', '绿'),
  (2034, 7, '猴', '红'),
  (2034, 8, '羊', '红'),
  (2034, 9, '马', '蓝'),
  (2034, 10, '蛇', '蓝'),
  (2034, 11, '龙', '绿'),
  (2034, 12, '兔', '红'),
  (2034, 13, '虎', '红'),
  (2034, 14, '牛', '蓝'),
  (2034, 15, '鼠', '蓝'),
  (2034, 16, '猪', '绿'),
  (2034, 17, '狗', '绿'),
  (2034, 18, '鸡', '红'),
  (2034, 19, '猴', '红'),
  (2034, 20, '羊', '蓝'),
  (2034, 21, '马', '绿'),
  (2034, 22, '蛇', '绿'),
  (2034, 23, '龙', '红'),
  (2034, 24, '兔', '红'),
  (2034, 25, '虎', '蓝'),
  (2034, 26, '牛', '蓝'),
  (2034, 27, '鼠', '绿'),
  (2034, 28, '猪', '绿'),
  (2034, 29, '狗', '红'),
  (2034, 30, '鸡', '红'),
  (2034, 31, '猴', '蓝'),
  (2034, 32, '羊', '绿'),
  (2034, 33, '马', '绿'),
  (2034, 34, '蛇', '红'),
  (2034, 35, '龙', '红'),
  (2034, 36, '兔', '蓝'),
  (2034, 37, '虎', '蓝'),
  (2034, 38, '牛', '绿'),
  (2034, 39, '鼠', '绿'),
  (2034, 40, '猪', '红'),
  (2034, 41, '狗', '蓝'),
  (2034, 42, '鸡', '蓝'),
  (2034, 43, '猴', '绿'),
  (2034, 44, '羊', '绿'),
  (2034, 45, '马', '红'),
  (2034, 46, '蛇', '红'),
  (2034, 47, '龙', '蓝'),
  (2034, 48, '兔', '蓝'),
  (2034, 49, '虎', '绿'),
  (2035, 1, '兔', '红'),
  (2035, 2, '虎', '红'),
  (2035, 3, '牛', '蓝'),
  (2035, 4, '鼠', '蓝'),
  (2035, 5, '猪', '绿'),
  (2035, 6, '狗', '绿'),
  (2035, 7, '鸡', '红'),
  (2035, 8, '猴', '红'),
  (2035, 9, '羊', '蓝'),
  (2035, 10, '马', '蓝'),
  (2035, 11, '蛇', '绿'),
  (2035, 12, '龙', '红'),
  (2035, 13, '兔', '红'),
  (2035, 14, '虎', '蓝'),
  (2035, 15, '牛', '蓝'),
  (2035, 16, '鼠', '绿'),
  (2035, 17, '猪', '绿'),
  (2035, 18, '狗', '红'),
  (2035, 19, '鸡', '红'),
  (2035, 20, '猴', '蓝'),
  (2035, 21, '羊', '绿'),
  (2035, 22, '马', '绿'),
  (2035, 23, '蛇', '红'),
  (2035, 24, '龙', '红'),
  (2035, 25, '兔', '蓝'),
  (2035, 26, '虎', '蓝'),
  (2035, 27, '牛', '绿'),
  (2035, 28, '鼠', '绿'),
  (2035, 29, '猪', '红'),
  (2035, 30, '狗', '红'),
  (2035, 31, '鸡', '蓝'),
  (2035, 32, '猴', '绿'),
  (2035, 33, '羊', '绿'),
  (2035, 34, '马', '红'),
  (2035, 35, '蛇', '红'),
  (2035, 36, '龙', '蓝'),
  (2035, 37, '兔', '蓝'),
  (2035, 38, '虎', '绿'),
  (2035, 39, '牛', '绿'),
  (2035, 40, '鼠', '红'),
  (2035, 41, '猪', '蓝'),
  (2035, 42, '狗', '蓝'),
  (2035, 43, '鸡', '绿'),
  (2035, 44, '猴', '绿'),
  (2035, 45, '羊', '红'),
  (2035, 46, '马', '红'),
  (2035, 47, '蛇', '蓝'),
  (2035, 48, '龙', '蓝'),
  (2035, 49, '兔', '绿'),
  (2036, 1, '龙', '红'),
  (2036, 2, '兔', '红'),
  (2036, 3, '虎', '蓝'),
  (2036, 4, '牛', '蓝'),
  (2036, 5, '鼠', '绿'),
  (2036, 6, '猪', '绿'),
  (2036, 7, '狗', '红'),
  (2036, 8, '鸡', '红'),
  (2036, 9, '猴', '蓝'),
  (2036, 10, '羊', '蓝'),
  (2036, 11, '马', '绿'),
  (2036, 12, '蛇', '红'),
  (2036, 13, '龙', '红'),
  (2036, 14, '兔', '蓝'),
  (2036, 15, '虎', '蓝'),
  (2036, 16, '牛', '绿'),
  (2036, 17, '鼠', '绿'),
  (2036, 18, '猪', '红'),
  (2036, 19, '狗', '红'),
  (2036, 20, '鸡', '蓝'),
  (2036, 21, '猴', '绿'),
  (2036, 22, '羊', '绿'),
  (2036, 23, '马', '红'),
  (2036, 24, '蛇', '红'),
  (2036, 25, '龙', '蓝'),
  (2036, 26, '兔', '蓝'),
  (2036, 27, '虎', '绿'),
  (2036, 28, '牛', '绿'),
  (2036, 29, '鼠', '红'),
  (2036, 30, '猪', '红'),
  (2036, 31, '狗', '蓝'),
  (2036, 32, '鸡', '绿'),
  (2036, 33, '猴', '绿'),
  (2036, 34, '羊', '红'),
  (2036, 35, '马', '红'),
  (2036, 36, '蛇', '蓝'),
  (2036, 37, '龙', '蓝'),
  (2036, 38, '兔', '绿'),
  (2036, 39, '虎', '绿'),
  (2036, 40, '牛', '红'),
  (2036, 41, '鼠', '蓝'),
  (2036, 42, '猪', '蓝'),
  (2036, 43, '狗', '绿'),
  (2036, 44, '鸡', '绿'),
  (2036, 45, '猴', '红'),
  (2036, 46, '羊', '红'),
  (2036, 47, '马', '蓝'),
  (2036, 48, '蛇', '蓝'),
  (2036, 49, '龙', '绿'),
  (2037, 1, '蛇', '红'),
  (2037, 2, '龙', '红'),
  (2037, 3, '兔', '蓝'),
  (2037, 4, '虎', '蓝'),
  (2037, 5, '牛', '绿'),
  (2037, 6, '鼠', '绿'),
  (2037, 7, '猪', '红'),
  (2037, 8, '狗', '红'),
  (2037, 9, '鸡', '蓝'),
  (2037, 10, '猴', '蓝'),
  (2037, 11, '羊', '绿'),
  (2037, 12, '马', '红'),
  (2037, 13, '蛇', '红'),
  (2037, 14, '龙', '蓝'),
  (2037, 15, '兔', '蓝'),
  (2037, 16, '虎', '绿'),
  (2037, 17, '牛', '绿'),
  (2037, 18, '鼠', '红'),
  (2037, 19, '猪', '红'),
  (2037, 20, '狗', '蓝'),
  (2037, 21, '鸡', '绿'),
  (2037, 22, '猴', '绿'),
  (2037, 23, '羊', '红'),
  (2037, 24, '马', '红'),
  (2037, 25, '蛇', '蓝'),
  (2037, 26, '龙', '蓝'),
  (2037, 27, '兔', '绿'),
  (2037, 28, '虎', '绿'),
  (2037, 29, '牛', '红'),
  (2037, 30, '鼠', '红'),
  (2037, 31, '猪', '蓝'),
  (2037, 32, '狗', '绿'),
  (2037, 33, '鸡', '绿'),
  (2037, 34, '猴', '红'),
  (2037, 35, '羊', '红'),
  (2037, 36, '马', '蓝'),
  (2037, 37, '蛇', '蓝'),
  (2037, 38, '龙', '绿'),
  (2037, 39, '兔', '绿'),
  (2037, 40, '虎', '红'),
  (2037, 41, '牛', '蓝'),
  (2037, 42, '鼠', '蓝'),
  (2037, 43, '猪', '绿'),
  (2037, 44, '狗', '绿'),
  (2037, 45, '鸡', '红'),
  (2037, 46, '猴', '红'),
  (2037, 47, '羊', '蓝'),
  (2037, 48, '马', '蓝'),
  (2037, 49, '蛇', '绿'),
  (2038, 1, '马', '红'),
  (2038, 2, '蛇', '红'),
  (2038, 3, '龙', '蓝'),
  (2038, 4, '兔', '蓝'),
  (2038, 5, '虎', '绿'),
  (2038, 6, '牛', '绿'),
  (2038, 7, '鼠', '红'),
  (2038, 8, '猪', '红'),
  (2038, 9, '狗', '蓝'),
  (2038, 10, '鸡', '蓝'),
  (2038, 11, '猴', '绿'),
  (2038, 12, '羊', '红'),
  (2038, 13, '马', '红'),
  (2038, 14, '蛇', '蓝'),
  (2038, 15, '龙', '蓝'),
  (2038, 16, '兔', '绿'),
  (2038, 17, '虎', '绿'),
  (2038, 18, '牛', '红'),
  (2038, 19, '鼠', '红'),
  (2038, 20, '猪', '蓝'),
  (2038, 21, '狗', '绿'),
  (2038, 22, '鸡', '绿'),
  (2038, 23, '猴', '红'),
  (2038, 24, '羊', '红'),
  (2038, 25, '马', '蓝'),
  (2038, 26, '蛇', '蓝'),
  (2038, 27, '龙', '绿'),
  (2038, 28, '兔', '绿'),
  (2038, 29, '虎', '红'),
  (2038, 30, '牛', '红'),
  (2038, 31, '鼠', '蓝'),
  (2038, 32, '猪', '绿'),
  (2038, 33, '狗', '绿'),
  (2038, 34, '鸡', '红'),
  (2038, 35, '猴', '红'),
  (2038, 36, '羊', '蓝'),
  (2038, 37, '马', '蓝'),
  (2038, 38, '蛇', '绿'),
  (2038, 39, '龙', '绿'),
  (2038, 40, '兔', '红'),
  (2038, 41, '虎', '蓝'),
  (2038, 42, '牛', '蓝'),
  (2038, 43, '鼠', '绿'),
  (2038, 44, '猪', '绿'),
  (2038, 45, '狗', '红'),
  (2038, 46, '鸡', '红'),
  (2038, 47, '猴', '蓝'),
  (2038, 48, '羊', '蓝'),
  (2038, 49, '马', '绿'),
  (2039, 1, '羊', '红'),
  (2039, 2, '马', '红'),
  (2039, 3, '蛇', '蓝'),
  (2039, 4, '龙', '蓝'),
  (2039, 5, '兔', '绿'),
  (2039, 6, '虎', '绿'),
  (2039, 7, '牛', '红'),
  (2039, 8, '鼠', '红'),
  (2039, 9, '猪', '蓝'),
  (2039, 10, '狗', '蓝'),
  (2039, 11, '鸡', '绿'),
  (2039, 12, '猴', '红'),
  (2039, 13, '羊', '红'),
  (2039, 14, '马', '蓝'),
  (2039, 15, '蛇', '蓝'),
  (2039, 16, '龙', '绿'),
  (2039, 17, '兔', '绿'),
  (2039, 18, '虎', '红'),
  (2039, 19, '牛', '红'),
  (2039, 20, '鼠', '蓝'),
  (2039, 21, '猪', '绿'),
  (2039, 22, '狗', '绿'),
  (2039, 23, '鸡', '红'),
  (2039, 24, '猴', '红'),
  (2039, 25, '羊', '蓝'),
  (2039, 26, '马', '蓝'),
  (2039, 27, '蛇', '绿'),
  (2039, 28, '龙', '绿'),
  (2039, 29, '兔', '红'),
  (2039, 30, '虎', '红'),
  (2039, 31, '牛', '蓝'),
  (2039, 32, '鼠', '绿'),
  (2039, 33, '猪', '绿'),
  (2039, 34, '狗', '红'),
  (2039, 35, '鸡', '红'),
  (2039, 36, '猴', '蓝'),
  (2039, 37, '羊', '蓝'),
  (2039, 38, '马', '绿'),
  (2039, 39, '蛇', '绿'),
  (2039, 40, '龙', '红'),
  (2039, 41, '兔', '蓝'),
  (2039, 42, '虎', '蓝'),
  (2039, 43, '牛', '绿'),
  (2039, 44, '鼠', '绿'),
  (2039, 45, '猪', '红'),
  (2039, 46, '狗', '红'),
  (2039, 47, '鸡', '蓝'),
  (2039, 48, '猴', '蓝'),
  (2039, 49, '羊', '绿'),
  (2040, 1, '猴', '红'),
  (2040, 2, '羊', '红'),
  (2040, 3, '马', '蓝'),
  (2040, 4, '蛇', '蓝'),
  (2040, 5, '龙', '绿'),
  (2040, 6, '兔', '绿'),
  (2040, 7, '虎', '红'),
  (2040, 8, '牛', '红'),
  (2040, 9, '鼠', '蓝'),
  (2040, 10, '猪', '蓝'),
  (2040, 11, '狗', '绿'),
  (2040, 12, '鸡', '红'),
  (2040, 13, '猴', '红'),
  (2040, 14, '羊', '蓝'),
  (2040, 15, '马', '蓝'),
  (2040, 16, '蛇', '绿'),
  (2040, 17, '龙', '绿'),
  (2040, 18, '兔', '红'),
  (2040, 19, '虎', '红'),
  (2040, 20, '牛', '蓝'),
  (2040, 21, '鼠', '绿'),
  (2040, 22, '猪', '绿'),
  (2040, 23, '狗', '红'),
  (2040, 24, '鸡', '红'),
  (2040, 25, '猴', '蓝'),
  (2040, 26, '羊', '蓝'),
  (2040, 27, '马', '绿'),
  (2040, 28, '蛇', '绿'),
  (2040, 29, '龙', '红'),
  (2040, 30, '兔', '红'),
  (2040, 31, '虎', '蓝'),
  (2040, 32, '牛', '绿'),
  (2040, 33, '鼠', '绿'),
  (2040, 34, '猪', '红'),
  (2040, 35, '狗', '红'),
  (2040, 36, '鸡', '蓝'),
  (2040, 37, '猴', '蓝'),
  (2040, 38, '羊', '绿'),
  (2040, 39, '马', '绿'),
  (2040, 40, '蛇', '红'),
  (2040, 41, '龙', '蓝'),
  (2040, 42, '兔', '蓝'),
  (2040, 43, '虎', '绿'),
  (2040, 44, '牛', '绿'),
  (2040, 45, '鼠', '红'),
  (2040, 46, '猪', '红'),
  (2040, 47, '狗', '蓝'),
  (2040, 48, '鸡', '蓝'),
  (2040, 49, '猴', '绿'),
  (2041, 1, '鸡', '红'),
  (2041, 2, '猴', '红'),
  (2041, 3, '羊', '蓝'),
  (2041, 4, '马', '蓝'),
  (2041, 5, '蛇', '绿'),
  (2041, 6, '龙', '绿'),
  (2041, 7, '兔', '红'),
  (2041, 8, '虎', '红'),
  (2041, 9, '牛', '蓝'),
  (2041, 10, '鼠', '蓝'),
  (2041, 11, '猪', '绿'),
  (2041, 12, '狗', '红'),
  (2041, 13, '鸡', '红'),
  (2041, 14, '猴', '蓝'),
  (2041, 15, '羊', '蓝'),
  (2041, 16, '马', '绿'),
  (2041, 17, '蛇', '绿'),
  (2041, 18, '龙', '红'),
  (2041, 19, '兔', '红'),
  (2041, 20, '虎', '蓝'),
  (2041, 21, '牛', '绿'),
  (2041, 22, '鼠', '绿'),
  (2041, 23, '猪', '红'),
  (2041, 24, '狗', '红'),
  (2041, 25, '鸡', '蓝'),
  (2041, 26, '猴', '蓝'),
  (2041, 27, '羊', '绿'),
  (2041, 28, '马', '绿'),
  (2041, 29, '蛇', '红'),
  (2041, 30, '龙', '红'),
  (2041, 31, '兔', '蓝'),
  (2041, 32, '虎', '绿'),
  (2041, 33, '牛', '绿'),
  (2041, 34, '鼠', '红'),
  (2041, 35, '猪', '红'),
  (2041, 36, '狗', '蓝'),
  (2041, 37, '鸡', '蓝'),
  (2041, 38, '猴', '绿'),
  (2041, 39, '羊', '绿'),
  (2041, 40, '马', '红'),
  (2041, 41, '蛇', '蓝'),
  (2041, 42, '龙', '蓝'),
  (2041, 43, '兔', '绿'),
  (2041, 44, '虎', '绿'),
  (2041, 45, '牛', '红'),
  (2041, 46, '鼠', '红'),
  (2041, 47, '猪', '蓝'),
  (2041, 48, '狗', '蓝'),
  (2041, 49, '鸡', '绿'),
  (2042, 1, '狗', '红'),
  (2042, 2, '鸡', '红'),
  (2042, 3, '猴', '蓝'),
  (2042, 4, '羊', '蓝'),
  (2042, 5, '马', '绿'),
  (2042, 6, '蛇', '绿'),
  (2042, 7, '龙', '红'),
  (2042, 8, '兔', '红'),
  (2042, 9, '虎', '蓝'),
  (2042, 10, '牛', '蓝'),
  (2042, 11, '鼠', '绿'),
  (2042, 12, '猪', '红'),
  (2042, 13, '狗', '红'),
  (2042, 14, '鸡', '蓝'),
  (2042, 15, '猴', '蓝'),
  (2042, 16, '羊', '绿'),
  (2042, 17, '马', '绿'),
  (2042, 18, '蛇', '红'),
  (2042, 19, '龙', '红'),
  (2042, 20, '兔', '蓝'),
  (2042, 21, '虎', '绿'),
  (2042, 22, '牛', '绿'),
  (2042, 23, '鼠', '红'),
  (2042, 24, '猪', '红'),
  (2042, 25, '狗', '蓝'),
  (2042, 26, '鸡', '蓝'),
  (2042, 27, '猴', '绿'),
  (2042, 28, '羊', '绿'),
  (2042, 29, '马', '红'),
  (2042, 30, '蛇', '红'),
  (2042, 31, '龙', '蓝'),
  (2042, 32, '兔', '绿'),
  (2042, 33, '虎', '绿'),
  (2042, 34, '牛', '红'),
  (2042, 35, '鼠', '红'),
  (2042, 36, '猪', '蓝'),
  (2042, 37, '狗', '蓝'),
  (2042, 38, '鸡', '绿'),
  (2042, 39, '猴', '绿'),
  (2042, 40, '羊', '红'),
  (2042, 41, '马', '蓝'),
  (2042, 42, '蛇', '蓝'),
  (2042, 43, '龙', '绿'),
  (2042, 44, '兔', '绿'),
  (2042, 45, '虎', '红'),
  (2042, 46, '牛', '红'),
  (2042, 47, '鼠', '蓝'),
  (2042, 48, '猪', '蓝'),
  (2042, 49, '狗', '绿'),
  (2043, 1, '猪', '红'),
  (2043, 2, '狗', '红'),
  (2043, 3, '鸡', '蓝'),
  (2043, 4, '猴', '蓝'),
  (2043, 5, '羊', '绿'),
  (2043, 6, '马', '绿'),
  (2043, 7, '蛇', '红'),
  (2043, 8, '龙', '红'),
  (2043, 9, '兔', '蓝'),
  (2043, 10, '虎', '蓝'),
  (2043, 11, '牛', '绿'),
  (2043, 12, '鼠', '红'),
  (2043, 13, '猪', '红'),
  (2043, 14, '狗', '蓝'),
  (2043, 15, '鸡', '蓝'),
  (2043, 16, '猴', '绿'),
  (2043, 17, '羊', '绿'),
  (2043, 18, '马', '红'),
  (2043, 19, '蛇', '红'),
  (2043, 20, '龙', '蓝'),
  (2043, 21, '兔', '绿'),
  (2043, 22, '虎', '绿'),
  (2043, 23, '牛', '红'),
  (2043, 24, '鼠', '红'),
  (2043, 25, '猪', '蓝'),
  (2043, 26, '狗', '蓝'),
  (2043, 27, '鸡', '绿'),
  (2043, 28, '猴', '绿'),
  (2043, 29, '羊', '红'),
  (2043, 30, '马', '红'),
  (2043, 31, '蛇', '蓝'),
  (2043, 32, '龙', '绿'),
  (2043, 33, '兔', '绿'),
  (2043, 34, '虎', '红'),
  (2043, 35, '牛', '红'),
  (2043, 36, '鼠', '蓝'),
  (2043, 37, '猪', '蓝'),
  (2043, 38, '狗', '绿'),
  (2043, 39, '鸡', '绿'),
  (2043, 40, '猴', '红'),
  (2043, 41, '羊', '蓝'),
  (2043, 42, '马', '蓝'),
  (2043, 43, '蛇', '绿'),
  (2043, 44, '龙', '绿'),
  (2043, 45, '兔', '红'),
  (2043, 46, '虎', '红'),
  (2043, 47, '牛', '蓝'),
  (2043, 48, '鼠', '蓝'),
  (2043, 49, '猪', '绿')
ON DUPLICATE KEY UPDATE
  `zodiac` = VALUES(`zodiac`),
  `color` = VALUES(`color`);

-- 配置管理 → 号码对照
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `menu_scope`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('config.numberMap', 'group.config', '号码对照', '/config/number-map', 'item', 'business', 50, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code` = VALUES(`parent_code`),
  `title` = VALUES(`title`),
  `path` = VALUES(`path`),
  `menu_type` = VALUES(`menu_type`),
  `menu_scope` = VALUES(`menu_scope`),
  `sort_order` = VALUES(`sort_order`),
  `status` = VALUES(`status`),
  `mobile_visible` = VALUES(`mobile_visible`);

SELECT COUNT(*) AS total_rows, COUNT(DISTINCT lunar_year) AS years,
       MIN(lunar_year) AS min_year, MAX(lunar_year) AS max_year
FROM `conf_number_map`;

SELECT lunar_year, zodiac, COUNT(*) AS n
FROM `conf_number_map`
GROUP BY lunar_year, zodiac
HAVING n = 5
ORDER BY lunar_year, zodiac;

-- ===== lottery_14-平台栏目URL补录.sql =====
USE lottery;
START TRANSACTION;
-- 独家 / 独家9肖
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6b6b2e373337373939612e636f6d3a313838382f' USING utf8mb4), plat_url_display=CONVERT(X'e78bace5aeb620c2b720e78bace5aeb639e8829620c2b7206b6b2e373337373939612e636f6d3a31383838' USING utf8mb4) WHERE id=66 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e78bace5aeb639e88296' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 独家 / 澳门闲情网
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f7a6875616e71752f39383035' USING utf8mb4), plat_url_display=CONVERT(X'e78bace5aeb620c2b720e6beb3e997a8e997b2e68385e7bd9120c2b7202f6172745f7a6875616e71752f39383035' USING utf8mb4) WHERE id=65 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6beb3e997a8e997b2e68385e7bd91' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 123开奖 / 蝇营狗苟
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6a616363646270752e376f616972752d64393274772d667a7467762e776f726b3a31363637372f746f7069632f3233393334372e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'313233e5bc80e5a59620c2b720e89d87e890a5e78b97e88b9f20c2b7202f746f7069632f3233393334372e68746d6c' USING utf8mb4) WHERE id=4 AND deleted_at IS NULL AND plat_name=CONVERT(X'313233e5bc80e5a596' USING utf8mb4) AND plat_predict_name=CONVERT(X'e89d87e890a5e78b97e88b9f' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 盐卤香灯
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f666f72756d732f3136333938393633' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e79b90e58da4e9a699e781af20c2b720232f666f72756d732f3136333938393633' USING utf8mb4) WHERE id=27 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e79b90e58da4e9a699e781af' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 张果老 / 入骨思念
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6f76626c7169772e67657a63322d646a6c37772d626f61786e652e776f726b3a31373438382f746f7069632f3434383436302e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e5bca0e69e9ce8808120c2b720e585a5e9aaa8e6809de5bfb520c2b7202f746f7069632f3434383436302e68746d6c' USING utf8mb4) WHERE id=48 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5bca0e69e9ce88081' USING utf8mb4) AND plat_predict_name=CONVERT(X'e585a5e9aaa8e6809de5bfb5' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 停止学生
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f75736572732f313334352f666f72756d732f3136343031363931' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5819ce6ada2e5ada6e7949f20c2b720232f75736572732f313334352f666f72756d732f3136343031363931' USING utf8mb4) WHERE id=13 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5819ce6ada2e5ada6e7949f' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 吕洞宾 / 诗情画意
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6f7866657978692e65796378382d76353039342d6d67717866712e776f726b3a31373437372f746f7069632f3434383239392e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e59095e6b49ee5aebe20c2b720e8af97e68385e794bbe6848f20c2b7202f746f7069632f3434383239392e68746d6c' USING utf8mb4) WHERE id=43 AND deleted_at IS NULL AND plat_name=CONVERT(X'e59095e6b49ee5aebe' USING utf8mb4) AND plat_predict_name=CONVERT(X'e8af97e68385e794bbe6848f' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 1588 / 网红高手
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313133362e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'3135383820c2b720e7bd91e7baa2e9ab98e6898b20c2b7202f69642f313133362e68746d6c' USING utf8mb4) WHERE id=9 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7bd91e7baa2e9ab98e6898b' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 1588 / 独来独往
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313134362e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'3135383820c2b720e78bace69da5e78bace5be8020c2b7202f69642f313134362e68746d6c' USING utf8mb4) WHERE id=8 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e78bace69da5e78bace5be80' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合联盟 / 神算九肖
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f746675727661612e68306732682d71316530702d6974626566722e776f726b3a31373436362f746f7069632f3530313937362e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e88194e79b9f20c2b720e7a59ee7ae97e4b99de8829620c2b7202f746f7069632f3530313937362e68746d6c' USING utf8mb4) WHERE id=42 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e88194e79b9f' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a59ee7ae97e4b99de88296' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 大三巴 / 九肖中特
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7761796a64626c2e6d773332782d34626867762d767368736d732e776f726b3a31373435352f23616d' USING utf8mb4), plat_url_display=CONVERT(X'e5a4a7e4b889e5b7b420c2b720e4b99de88296e4b8ade789b920c2b72023616d' USING utf8mb4) WHERE id=44 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5a4a7e4b889e5b7b4' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b99de88296e4b8ade789b9' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 吉祥夏天
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f75736572732f34363432342f666f72756d732f3136333937373932' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e59089e7a5a5e5a48fe5a4a920c2b720232f75736572732f34363432342f666f72756d732f3136333937373932' USING utf8mb4) WHERE id=16 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e59089e7a5a5e5a48fe5a4a9' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 秋色宜人
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f666f72756d732f736561726368' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e7a78be889b2e5ae9ce4baba20c2b720232f666f72756d732f736561726368' USING utf8mb4) WHERE id=30 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a78be889b2e5ae9ce4baba' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 灵蛇网 / 九肖一码
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7a7373686e6f6b2e6969736d332d653574347a2d6a6c796b6d6f2e776f726b3a31363634342f23616d' USING utf8mb4), plat_url_display=CONVERT(X'e781b5e89b87e7bd9120c2b720e4b99de88296e4b880e7a08120c2b72023616d' USING utf8mb4) WHERE id=56 AND deleted_at IS NULL AND plat_name=CONVERT(X'e781b5e89b87e7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b99de88296e4b880e7a081' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 相信八戒
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f75736572732f3133303832372f666f72756d732f3136313039333138' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e79bb8e4bfa1e585abe6889220c2b720232f75736572732f3133303832372f666f72756d732f3136313039333138' USING utf8mb4) WHERE id=28 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e79bb8e4bfa1e585abe68892' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 错过火车
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f75736572732f323035362f666f72756d732f3136333939393735' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e99499e8bf87e781abe8bda620c2b720232f75736572732f323035362f666f72756d732f3136333939393735' USING utf8mb4) WHERE id=33 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e99499e8bf87e781abe8bda6' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 大上海 / 一肖一码
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7671796a6e6c75672e71743175362d76716a6a6c2d766b646e7a772e776f726b3a31363635352f' USING utf8mb4), plat_url_display=CONVERT(X'e5a4a7e4b88ae6b5b720c2b720e4b880e88296e4b880e7a08120c2b7207671796a6e6c75672e71743175362d76716a6a6c2d766b646e7a772e776f726b3a3136363535' USING utf8mb4) WHERE id=46 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5a4a7e4b88ae6b5b7' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b880e88296e4b880e7a081' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 停止武术
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f75736572732f34363036382f666f72756d732f3136343030353233' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5819ce6ada2e6ada6e69caf20c2b720232f75736572732f34363036382f666f72756d732f3136343030353233' USING utf8mb4) WHERE id=14 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5819ce6ada2e6ada6e69caf' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 独家 / 六合宝典站
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f7a6875616e71752f39383133' USING utf8mb4), plat_url_display=CONVERT(X'e78bace5aeb620c2b720e585ade59088e5ae9de585b8e7ab9920c2b7202f6172745f7a6875616e71752f39383133' USING utf8mb4) WHERE id=60 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e585ade59088e5ae9de585b8e7ab99' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 1588 / 风火佳人
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313134342f7469642f37372e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'3135383820c2b720e9a38ee781abe4bdb3e4baba20c2b7202f7469642f37372e68746d6c' USING utf8mb4) WHERE id=11 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e9a38ee781abe4bdb3e4baba' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 害怕妈祖
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f666f72756d732f3136343031313938' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5aeb3e68095e5a688e7a59620c2b720232f666f72756d732f3136343031313938' USING utf8mb4) WHERE id=22 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5aeb3e68095e5a688e7a596' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 抓马王 / 正弦定理
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f697566687867722e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3437333532312e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e68a93e9a9ace78e8b20c2b720e6ada3e5bca6e5ae9ae7908620c2b7202f746f7069632f3437333532312e68746d6c' USING utf8mb4) WHERE id=54 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e9a9ace78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6ada3e5bca6e5ae9ae79086' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合联盟 / 并不遥远
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f646468737675732e68306732682d71316530702d6974626566722e776f726b3a31373436362f746f7069632f3536333637352e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e88194e79b9f20c2b720e5b9b6e4b88de981a5e8bf9c20c2b7202f746f7069632f3536333637352e68746d6c' USING utf8mb4) WHERE id=39 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e88194e79b9f' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5b9b6e4b88de981a5e8bf9c' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 金牛网 / 九肖十码
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6b64707a65752e656d706f6f2d36707531642d61747462696b2e776f726b2f232f67616c6c65726965732f3136343030343536' USING utf8mb4), plat_url_display=CONVERT(X'e98791e7899be7bd9120c2b720e4b99de88296e58d81e7a08120c2b720232f67616c6c65726965732f3136343030343536' USING utf8mb4) WHERE id=70 AND deleted_at IS NULL AND plat_name=CONVERT(X'e98791e7899be7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b99de88296e58d81e7a081' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 123开奖 / 红颜白发
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6a616363646270752e376f616972752d64393274772d667a7467762e776f726b3a31363637372f746f7069632f3332323731362e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'313233e5bc80e5a59620c2b720e7baa2e9a29ce799bde58f9120c2b7202f746f7069632f3332323731362e68746d6c' USING utf8mb4) WHERE id=2 AND deleted_at IS NULL AND plat_name=CONVERT(X'313233e5bc80e5a596' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7baa2e9a29ce799bde58f91' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 年轻地图
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f666f72756d732f3136343031333734' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5b9b4e8bdbbe59cb0e59bbe20c2b720232f666f72756d732f3136343031333734' USING utf8mb4) WHERE id=23 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5b9b4e8bdbbe59cb0e59bbe' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 1588 / 无敌杀手
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313133382f7469642f37372e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'3135383820c2b720e697a0e6958ce69d80e6898b20c2b7202f7469642f37372e68746d6c' USING utf8mb4) WHERE id=6 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e697a0e6958ce69d80e6898b' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- AI智能网 / AI无错九肖
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f71626167756768732e6c6a706c712d33697a726c2d6a6e757772752e776f726b3a31363637372f746f7069632f3636313937322e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'4149e699bae883bde7bd9120c2b7204149e697a0e99499e4b99de8829620c2b7202f746f7069632f3636313937322e68746d6c' USING utf8mb4) WHERE id=35 AND deleted_at IS NULL AND plat_name=CONVERT(X'4149e699bae883bde7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'4149e697a0e99499e4b99de88296' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 123开奖 / 视同陌路
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6a616363646270752e376f616972752d64393274772d667a7467762e776f726b3a31363637372f746f7069632f3231393139302e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'313233e5bc80e5a59620c2b720e8a786e5908ce9998ce8b7af20c2b7202f746f7069632f3231393139302e68746d6c' USING utf8mb4) WHERE id=5 AND deleted_at IS NULL AND plat_name=CONVERT(X'313233e5bc80e5a596' USING utf8mb4) AND plat_predict_name=CONVERT(X'e8a786e5908ce9998ce8b7af' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 澳门关云 / 9肖8码
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f746d65796c67742e316b6673762d6f707230692d6d6a74767a622e776f726b3a31373435352f23616d' USING utf8mb4), plat_url_display=CONVERT(X'e6beb3e997a8e585b3e4ba9120c2b72039e8829638e7a08120c2b72023616d' USING utf8mb4) WHERE id=55 AND deleted_at IS NULL AND plat_name=CONVERT(X'e6beb3e997a8e585b3e4ba91' USING utf8mb4) AND plat_predict_name=CONVERT(X'39e8829638e7a081' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合联盟 / 奇迹九肖
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f646468737675732e68306732682d71316530702d6974626566722e776f726b3a31373436362f746f7069632f3530313937342e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e88194e79b9f20c2b720e5a587e8bfb9e4b99de8829620c2b7202f746f7069632f3530313937342e68746d6c' USING utf8mb4) WHERE id=38 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e88194e79b9f' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a587e8bfb9e4b99de88296' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 独家 / 澳门夜明珠
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f7a6875616e71752f39383130' USING utf8mb4), plat_url_display=CONVERT(X'e78bace5aeb620c2b720e6beb3e997a8e5a49ce6988ee78fa020c2b7202f6172745f7a6875616e71752f39383130' USING utf8mb4) WHERE id=62 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6beb3e997a8e5a49ce6988ee78fa0' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 习惯叶缘
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f34363039302f666f72756d732f3136343030353030' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e4b9a0e683afe58fb6e7bc9820c2b720232f75736572732f34363039302f666f72756d732f3136343030353030' USING utf8mb4) WHERE id=76 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b9a0e683afe58fb6e7bc98' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 私人气味
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313638392f666f72756d732f3136343030353733' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e7a781e4babae6b094e591b320c2b720232f75736572732f313638392f666f72756d732f3136343030353733' USING utf8mb4) WHERE id=29 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a781e4babae6b094e591b3' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 灵蛇网 / 半斤八两
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f686c69706a69692e6b756477372d34783873302d6d6e6b696a632e776f726b3a31373437372f746f7069632f3632323237382e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e781b5e89b87e7bd9120c2b720e58d8ae696a4e585abe4b8a420c2b7202f746f7069632f3632323237382e68746d6c' USING utf8mb4) WHERE id=58 AND deleted_at IS NULL AND plat_name=CONVERT(X'e781b5e89b87e7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e58d8ae696a4e585abe4b8a4' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 大上海 / 心慌意乱
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6e706f6c626d7a2e62646966752d34696b69372d77756a7164662e776f726b3a31373438382f746f7069632f3534383937332e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e5a4a7e4b88ae6b5b720c2b720e5bf83e6858ce6848fe4b9b120c2b7202f746f7069632f3534383937332e68746d6c' USING utf8mb4) WHERE id=47 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5a4a7e4b88ae6b5b7' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5bf83e6858ce6848fe4b9b1' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 白小姐 / 公西柔是
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6a616363646270752e376f616972752d64393274772d667a7467762e776f726b3a31363637372f746f7069632f3234343735342e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e799bde5b08fe5a79020c2b720e585ace8a5bfe69f94e698af20c2b7202f746f7069632f3234343735342e68746d6c' USING utf8mb4) WHERE id=67 AND deleted_at IS NULL AND plat_name=CONVERT(X'e799bde5b08fe5a790' USING utf8mb4) AND plat_predict_name=CONVERT(X'e585ace8a5bfe69f94e698af' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 独家 / 澳门铁粉
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f6773622f38313335' USING utf8mb4), plat_url_display=CONVERT(X'e78bace5aeb620c2b720e6beb3e997a8e99381e7b28920c2b7202f6172745f6773622f38313335' USING utf8mb4) WHERE id=64 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6beb3e997a8e99381e7b289' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 灵蛇网 / 亡在旦夕
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f686c69706a69692e6b756477372d34783873302d6d6e6b696a632e776f726b3a31373437372f746f7069632f3632323135342e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e781b5e89b87e7bd9120c2b720e4baa1e59ca8e697a6e5a49520c2b7202f746f7069632f3632323135342e68746d6c' USING utf8mb4) WHERE id=57 AND deleted_at IS NULL AND plat_name=CONVERT(X'e781b5e89b87e7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4baa1e59ca8e697a6e5a495' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 天然木马
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f363139362f666f72756d732f3136343033393438' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5a4a9e784b6e69ca8e9a9ac20c2b720232f75736572732f363139362f666f72756d732f3136343033393438' USING utf8mb4) WHERE id=18 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a4a9e784b6e69ca8e9a9ac' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 123开奖 / 实力九肖
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7a7868766e6b6a2e37746965682d34373130362d6b686971796c2e776f726b3a31363632322f746f7069632f3138353435342e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'313233e5bc80e5a59620c2b720e5ae9ee58a9be4b99de8829620c2b7202f746f7069632f3138353435342e68746d6c' USING utf8mb4) WHERE id=1 AND deleted_at IS NULL AND plat_name=CONVERT(X'313233e5bc80e5a596' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5ae9ee58a9be4b99de88296' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 线上晚餐
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313337302f666f72756d732f3136343030323831' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e7babfe4b88ae6999ae9a49020c2b720232f75736572732f313337302f666f72756d732f3136343030323831' USING utf8mb4) WHERE id=31 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7babfe4b88ae6999ae9a490' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 文化青春
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313235312f666f72756d732f3136343032303333' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e69687e58c96e99d92e698a520c2b720232f75736572732f313235312f666f72756d732f3136343032303333' USING utf8mb4) WHERE id=24 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e69687e58c96e99d92e698a5' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 孤芳自赏
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f3131363138302f666f72756d732f3136343030393838' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5ada4e88ab3e887aae8b58f20c2b720232f75736572732f3131363138302f666f72756d732f3136343030393838' USING utf8mb4) WHERE id=21 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5ada4e88ab3e887aae8b58f' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 张果老 / 生人勿近
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6f76626c7169772e67657a63322d646a6c37772d626f61786e652e776f726b3a31373438382f746f7069632f3434383439322e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e5bca0e69e9ce8808120c2b720e7949fe4babae58bbfe8bf9120c2b7202f746f7069632f3434383439322e68746d6c' USING utf8mb4) WHERE id=49 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5bca0e69e9ce88081' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7949fe4babae58bbfe8bf91' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 抓码王 / 栩栩如生
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f776470717665716f2e65666b6472722d637476746d2d6b6b726568782e776f726b3a31363634342f746f7069632f3433383138322e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e6a0a9e6a0a9e5a682e7949f20c2b7202f746f7069632f3433383138322e68746d6c' USING utf8mb4) WHERE id=52 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6a0a9e6a0a9e5a682e7949f' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 红牛网 / 无错九肖王
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f66666630312e39376668773838323667672e636f6d3a383832362f6262732f62627330342e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e7baa2e7899be7bd9120c2b720e697a0e99499e4b99de88296e78e8b20c2b7202f6262732f62627330342e68746d6c' USING utf8mb4) WHERE id=68 AND deleted_at IS NULL AND plat_name=CONVERT(X'e7baa2e7899be7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e697a0e99499e4b99de88296e78e8b' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 陈旧道士
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313238312f666f72756d732f3136343034383630' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e99988e697a7e98193e5a3ab20c2b720232f75736572732f313238312f666f72756d732f3136343034383630' USING utf8mb4) WHERE id=34 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e99988e697a7e98193e5a3ab' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 雷锋网 / 全网最精准
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f687462726c71622e6f623464712d75713679722d746f736669662e776f726b3a31373436362f746f7069632f3338323337342e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e99bb7e9948be7bd9120c2b720e585a8e7bd91e69c80e7b2bee5878620c2b7202f746f7069632f3338323337342e68746d6c' USING utf8mb4) WHERE id=74 AND deleted_at IS NULL AND plat_name=CONVERT(X'e99bb7e9948be7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e585a8e7bd91e69c80e7b2bee58786' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合联盟 / 神准九肖
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f746675727661612e68306732682d71316530702d6974626566722e776f726b3a31373436362f746f7069632f3530313936352e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e88194e79b9f20c2b720e7a59ee58786e4b99de8829620c2b7202f746f7069632f3530313936352e68746d6c' USING utf8mb4) WHERE id=41 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e88194e79b9f' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a59ee58786e4b99de88296' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 独家 / 六合彩论坛
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f7a6875616e71752f39383132' USING utf8mb4), plat_url_display=CONVERT(X'e78bace5aeb620c2b720e585ade59088e5bda9e8aebae59d9b20c2b7202f6172745f7a6875616e71752f39383132' USING utf8mb4) WHERE id=61 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e585ade59088e5bda9e8aebae59d9b' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 大三巴 / 客似云来
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f7761796a64626c2e6d773332782d34626867762d767368736d732e776f726b3a31373435352f746f7069632f3436333936392e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e5a4a7e4b889e5b7b420c2b720e5aea2e4bcbce4ba91e69da520c2b7202f746f7069632f3436333936392e68746d6c' USING utf8mb4) WHERE id=45 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5a4a7e4b889e5b7b4' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5aea2e4bcbce4ba91e69da5' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 金牛网 / 九肖30码
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f656d727064632e74726c666f2d6b6a6861682d7368697674692e776f726b2f232f67616c6c65726965732f3136343030313233' USING utf8mb4), plat_url_display=CONVERT(X'e98791e7899be7bd9120c2b720e4b99de882963330e7a08120c2b720232f67616c6c65726965732f3136343030313233' USING utf8mb4) WHERE id=69 AND deleted_at IS NULL AND plat_name=CONVERT(X'e98791e7899be7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b99de882963330e7a081' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 抓码王 / 悲天悯人
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f697566687867722e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3438353534342e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e682b2e5a4a9e682afe4baba20c2b7202f746f7069632f3438353534342e68746d6c' USING utf8mb4) WHERE id=51 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e682b2e5a4a9e682afe4baba' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 灵蛇网 / 福星高照
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f686c69706a69692e6b756477372d34783873302d6d6e6b696a632e776f726b3a31373437372f746f7069632f3632323236392e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e781b5e89b87e7bd9120c2b720e7a68fe6989fe9ab98e785a720c2b7202f746f7069632f3632323236392e68746d6c' USING utf8mb4) WHERE id=59 AND deleted_at IS NULL AND plat_name=CONVERT(X'e781b5e89b87e7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a68fe6989fe9ab98e785a7' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 1588 / 美丽人生
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313134372e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'3135383820c2b720e7be8ee4b8bde4babae7949f20c2b7202f69642f313134372e68746d6c' USING utf8mb4) WHERE id=10 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7be8ee4b8bde4babae7949f' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 抓马王 / 亡羊补牢
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f697566687867722e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3433393138302e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e68a93e9a9ace78e8b20c2b720e4baa1e7be8ae8a1a5e789a220c2b7202f746f7069632f3433393138302e68746d6c' USING utf8mb4) WHERE id=53 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e9a9ace78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4baa1e7be8ae8a1a5e789a2' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 听海
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f726174736561792e61676962616d2d3363353232362d726b7963632e776f726b2f232f75736572732f3130313838362f666f72756d732f3134323433303436' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e590ace6b5b720c2b720232f75736572732f3130313838362f666f72756d732f3134323433303436' USING utf8mb4) WHERE id=17 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e590ace6b5b7' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合宝典 / 解六合宝典
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f716d61757378652e676c3832692d7a786734302d616b7a6a6b642e63796f753a31373435352f23616d' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e8a7a3e585ade59088e5ae9de585b820c2b72023616d' USING utf8mb4) WHERE id=37 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e8a7a3e585ade59088e5ae9de585b8' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 好奇乐曲
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313231362f666f72756d732f3136343034323438' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5a5bde5a587e4b990e69bb220c2b720232f75736572732f313231362f666f72756d732f3136343034323438' USING utf8mb4) WHERE id=20 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a5bde5a587e4b990e69bb2' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 独家 / 澳门小鱼儿
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6b6b2e3733373739392e63633a313838382f6172745f7a6875616e71752f39383037' USING utf8mb4), plat_url_display=CONVERT(X'e78bace5aeb620c2b720e6beb3e997a8e5b08fe9b1bce584bf20c2b7202f6172745f7a6875616e71752f39383037' USING utf8mb4) WHERE id=63 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6beb3e997a8e5b08fe9b1bce584bf' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 铁算盘 / 七口八嘴
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6c646172747a6b2e7a6d6c69632d65357977352d68746b6774722e776f726b3a31363637372f746f7069632f3232323635382e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e99381e7ae97e79b9820c2b720e4b883e58fa3e585abe598b420c2b7202f746f7069632f3232323635382e68746d6c' USING utf8mb4) WHERE id=71 AND deleted_at IS NULL AND plat_name=CONVERT(X'e99381e7ae97e79b98' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b883e58fa3e585abe598b4' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 可怕项链
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f333330372f666f72756d732f3136343035303330' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e58fafe68095e9a1b9e993be20c2b720232f75736572732f333330372f666f72756d732f3136343035303330' USING utf8mb4) WHERE id=15 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e58fafe68095e9a1b9e993be' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 独特艾玛
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313339342f666f72756d732f3136343034343831' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e78bace789b9e889bee78e9b20c2b720232f75736572732f313339342f666f72756d732f3136343034343831' USING utf8mb4) WHERE id=26 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e78bace789b9e889bee78e9b' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 奇怪火塘
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f363135362f666f72756d732f3136343031373637' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5a587e680aae781abe5a19820c2b720232f75736572732f363135362f666f72756d732f3136343031373637' USING utf8mb4) WHERE id=19 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a587e680aae781abe5a198' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 1588 / 楼门口排
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313133392e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'3135383820c2b720e6a5bce997a8e58fa3e68e9220c2b7202f69642f313133392e68746d6c' USING utf8mb4) WHERE id=7 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6a5bce997a8e58fa3e68e92' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 群情鼎沸
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f3131363135362f666f72756d732f3136343031313134' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e7bea4e68385e9bc8ee6b2b820c2b720232f75736572732f3131363135362f666f72756d732f3136343031313134' USING utf8mb4) WHERE id=32 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7bea4e68385e9bc8ee6b2b8' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 热爱青春
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313537362f666f72756d732f3136343034393132' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e783ade788b1e99d92e698a520c2b720232f75736572732f313537362f666f72756d732f3136343034393132' USING utf8mb4) WHERE id=25 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e783ade788b1e99d92e698a5' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- AI智能网 / AI智能分析
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f71626167756768732e6c6a706c712d33697a726c2d6a6e757772752e776f726b3a31363637372f' USING utf8mb4), plat_url_display=CONVERT(X'4149e699bae883bde7bd9120c2b7204149e699bae883bde58886e69e9020c2b72071626167756768732e6c6a706c712d33697a726c2d6a6e757772752e776f726b3a3136363737' USING utf8mb4) WHERE id=36 AND deleted_at IS NULL AND plat_name=CONVERT(X'4149e699bae883bde7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'4149e699bae883bde58886e69e90' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 独家 / 精准四肖
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6b6b2e373337373939742e636f6d3a313838382f' USING utf8mb4), plat_url_display=CONVERT(X'e78bace5aeb620c2b720e7b2bee58786e59b9be8829620c2b7206b6b2e373337373939742e636f6d3a31383838' USING utf8mb4) WHERE id=105 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7b2bee58786e59b9be88296' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 独家 / 天线宝宝
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e373337373939742e636f6d3a313838382f6172745f7a6875616e71752f39383430' USING utf8mb4), plat_url_display=CONVERT(X'e78bace5aeb620c2b720e5a4a9e7babfe5ae9de5ae9d20c2b7202f6172745f7a6875616e71752f39383430' USING utf8mb4) WHERE id=102 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a4a9e7babfe5ae9de5ae9d' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 独家 / 救世观音
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6b6b2e373337373939742e636f6d3a313838382f6172745f7a6875616e71752f39383338' USING utf8mb4), plat_url_display=CONVERT(X'e78bace5aeb620c2b720e69591e4b896e8a782e99fb320c2b7202f6172745f7a6875616e71752f39383338' USING utf8mb4) WHERE id=104 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e69591e4b896e8a782e99fb3' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 独家 / 报财神童
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6b6b2e373337373939742e636f6d3a313838382f6172745f7a6875616e71752f39383334' USING utf8mb4), plat_url_display=CONVERT(X'e78bace5aeb620c2b720e68aa5e8b4a2e7a59ee7aba520c2b7202f6172745f7a6875616e71752f39383334' USING utf8mb4) WHERE id=103 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e68aa5e8b4a2e7a59ee7aba5' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 抓码王 / 纵横四肖
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f737665707276682e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3533313830362e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e7bab5e6a8aae59b9be8829620c2b7202f746f7069632f3533313830362e68746d6c' USING utf8mb4) WHERE id=100 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7bab5e6a8aae59b9be88296' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 抓码王 / 恍然大悟
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f737665707276682e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3433393231352e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e6818de784b6e5a4a7e6829f20c2b7202f746f7069632f3433393231352e68746d6c' USING utf8mb4) WHERE id=98 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6818de784b6e5a4a7e6829f' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 抓码王 / 悲喜交集
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f737665707276682e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3438353038342e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e682b2e5969ce4baa4e99b8620c2b7202f746f7069632f3438353038342e68746d6c' USING utf8mb4) WHERE id=99 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e682b2e5969ce4baa4e99b86' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 抓码王 / 一颦一笑
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f737665707276682e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3531313532382e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e4b880e9a2a6e4b880e7ac9120c2b7202f746f7069632f3531313532382e68746d6c' USING utf8mb4) WHERE id=97 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b880e9a2a6e4b880e7ac91' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 抓码王 / 苍劲有力
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f776470717665716f2e65666b6472722d637476746d2d6b6b726568782e776f726b3a31363634342f746f7069632f3536303533332e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e88b8de58ab2e69c89e58a9b20c2b7202f746f7069632f3536303533332e68746d6c' USING utf8mb4) WHERE id=101 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e88b8de58ab2e69c89e58a9b' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 老奇人 / 四肖四码
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f78696e6b6e626e2e38736167762d7a7473726b2d77696a767a762e776f726b3a31373435352f23616d' USING utf8mb4), plat_url_display=CONVERT(X'e88081e5a587e4baba20c2b720e59b9be88296e59b9be7a08120c2b72023616d' USING utf8mb4) WHERE id=107 AND deleted_at IS NULL AND plat_name=CONVERT(X'e88081e5a587e4baba' USING utf8mb4) AND plat_predict_name=CONVERT(X'e59b9be88296e59b9be7a081' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 老奇人 / 流水四肖
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f78696e6b6e626e2e38736167762d7a7473726b2d77696a767a762e776f726b3a31373435352f746f7069632f3639373932372e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e88081e5a587e4baba20c2b720e6b581e6b0b4e59b9be8829620c2b7202f746f7069632f3639373932372e68746d6c' USING utf8mb4) WHERE id=108 AND deleted_at IS NULL AND plat_name=CONVERT(X'e88081e5a587e4baba' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6b581e6b0b4e59b9be88296' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 体贴石膏
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f32393635332f666f72756d732f3136333730313839' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e4bd93e8b4b4e79fb3e8868f20c2b720232f75736572732f32393635332f666f72756d732f3136333730313839' USING utf8mb4) WHERE id=94 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4bd93e8b4b4e79fb3e8868f' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 奇怪晚餐
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313235382f666f72756d732f3136333237303134' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5a587e680aae6999ae9a49020c2b720232f75736572732f313235382f666f72756d732f3136333237303134' USING utf8mb4) WHERE id=95 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a587e680aae6999ae9a490' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合宝典 / 至圣先师
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3435353731332e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e887b3e59ca3e58588e5b88820c2b7202f746f7069632f3435353731332e68746d6c' USING utf8mb4) WHERE id=96 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e887b3e59ca3e58588e5b888' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 无双棒球
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f333733332f666f72756d732f3136333232343438' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e697a0e58f8ce6a392e7908320c2b720232f75736572732f333733332f666f72756d732f3136333232343438' USING utf8mb4) WHERE id=83 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e697a0e58f8ce6a392e79083' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 短发鸟儿
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f323035352f666f72756d732f3136343030303131' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e79fade58f91e9b89fe584bf20c2b720232f75736572732f323035352f666f72756d732f3136343030303131' USING utf8mb4) WHERE id=85 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e79fade58f91e9b89fe584bf' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 不幸公园
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f333439332f666f72756d732f3136333538303437' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e4b88de5b9b8e585ace59bad20c2b720232f75736572732f333439332f666f72756d732f3136333538303437' USING utf8mb4) WHERE id=77 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b88de5b9b8e585ace59bad' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 泼辣孔明
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f32393637312f666f72756d732f3136333038363537' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e6b3bce8bea3e5ad94e6988e20c2b720232f75736572732f32393637312f666f72756d732f3136333038363537' USING utf8mb4) WHERE id=84 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6b3bce8bea3e5ad94e6988e' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 破旧协会
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f33303132352f666f72756d732f3136333339393333' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e7a0b4e697a7e58d8fe4bc9a20c2b720232f75736572732f33303132352f666f72756d732f3136333339393333' USING utf8mb4) WHERE id=86 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a0b4e697a7e58d8fe4bc9a' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合宝典 / 顺从强风
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3631343936382e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e9a1bae4bb8ee5bcbae9a38e20c2b7202f746f7069632f3631343936382e68746d6c' USING utf8mb4) WHERE id=92 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e9a1bae4bb8ee5bcbae9a38e' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合宝典 / 不远千里
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3438353234392e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e4b88de8bf9ce58d83e9878c20c2b7202f746f7069632f3438353234392e68746d6c' USING utf8mb4) WHERE id=87 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b88de8bf9ce58d83e9878c' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合宝典 / 年老色衰
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3539363137392e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e5b9b4e88081e889b2e8a1b020c2b7202f746f7069632f3539363137392e68746d6c' USING utf8mb4) WHERE id=89 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5b9b4e88081e889b2e8a1b0' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合宝典 / 步调一致
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3538373535352e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e6ada5e8b083e4b880e887b420c2b7202f746f7069632f3538373535352e68746d6c' USING utf8mb4) WHERE id=90 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6ada5e8b083e4b880e887b4' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合宝典 / 破旧月薪
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3639313433312e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e7a0b4e697a7e69c88e896aa20c2b7202f746f7069632f3639313433312e68746d6c' USING utf8mb4) WHERE id=91 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a0b4e697a7e69c88e896aa' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 六合宝典 / 仁义君子
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3437343634302e68746d6c' USING utf8mb4), plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e4bb81e4b989e5909be5ad9020c2b7202f746f7069632f3437343634302e68746d6c' USING utf8mb4) WHERE id=88 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4bb81e4b989e5909be5ad90' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 澳门天空 / 杨进心水
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f6773622f38313432' USING utf8mb4), plat_url_display=CONVERT(X'e6beb3e997a8e5a4a9e7a9ba20c2b720e69da8e8bf9be5bf83e6b0b420c2b7202f6172745f6773622f38313432' USING utf8mb4) WHERE id=93 AND deleted_at IS NULL AND plat_name=CONVERT(X'e6beb3e997a8e5a4a9e7a9ba' USING utf8mb4) AND plat_predict_name=CONVERT(X'e69da8e8bf9be5bf83e6b0b4' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 害怕强尼
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f323235362f666f72756d732f3136343031393237' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5aeb3e68095e5bcbae5b0bc20c2b720232f75736572732f323235362f666f72756d732f3136343031393237' USING utf8mb4) WHERE id=79 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5aeb3e68095e5bcbae5b0bc' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 独特世代
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313236322f666f72756d732f3136343035303337' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e78bace789b9e4b896e4bba320c2b720232f75736572732f313236322f666f72756d732f3136343035303337' USING utf8mb4) WHERE id=80 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e78bace789b9e4b896e4bba3' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 唯一强风
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313433312f666f72756d732f3136343034343030' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e594afe4b880e5bcbae9a38e20c2b720232f75736572732f313433312f666f72756d732f3136343034343030' USING utf8mb4) WHERE id=78 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e594afe4b880e5bcbae9a38e' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
-- 17图库 / 瘦弱作品
UPDATE platform_info SET plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f323633382f666f72756d732f3136343035313937' USING utf8mb4), plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e798a6e5bcb1e4bd9ce5938120c2b720232f75736572732f323633382f666f72756d732f3136343035313937' USING utf8mb4) WHERE id=81 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e798a6e5bcb1e4bd9ce59381' USING utf8mb4) AND (plat_web_url IS NULL OR TRIM(plat_web_url)='');
SELECT ROW_COUNT();
COMMIT;
SELECT COUNT(*) FROM platform_info WHERE (id=66 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e78bace5aeb639e88296' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6b6b2e373337373939612e636f6d3a313838382f' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e78bace5aeb620c2b720e78bace5aeb639e8829620c2b7206b6b2e373337373939612e636f6d3a31383838' USING utf8mb4)) OR (id=65 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6beb3e997a8e997b2e68385e7bd91' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f7a6875616e71752f39383035' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e78bace5aeb620c2b720e6beb3e997a8e997b2e68385e7bd9120c2b7202f6172745f7a6875616e71752f39383035' USING utf8mb4)) OR (id=4 AND deleted_at IS NULL AND plat_name=CONVERT(X'313233e5bc80e5a596' USING utf8mb4) AND plat_predict_name=CONVERT(X'e89d87e890a5e78b97e88b9f' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6a616363646270752e376f616972752d64393274772d667a7467762e776f726b3a31363637372f746f7069632f3233393334372e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'313233e5bc80e5a59620c2b720e89d87e890a5e78b97e88b9f20c2b7202f746f7069632f3233393334372e68746d6c' USING utf8mb4)) OR (id=27 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e79b90e58da4e9a699e781af' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f666f72756d732f3136333938393633' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e79b90e58da4e9a699e781af20c2b720232f666f72756d732f3136333938393633' USING utf8mb4)) OR (id=48 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5bca0e69e9ce88081' USING utf8mb4) AND plat_predict_name=CONVERT(X'e585a5e9aaa8e6809de5bfb5' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6f76626c7169772e67657a63322d646a6c37772d626f61786e652e776f726b3a31373438382f746f7069632f3434383436302e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e5bca0e69e9ce8808120c2b720e585a5e9aaa8e6809de5bfb520c2b7202f746f7069632f3434383436302e68746d6c' USING utf8mb4)) OR (id=13 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5819ce6ada2e5ada6e7949f' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f75736572732f313334352f666f72756d732f3136343031363931' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5819ce6ada2e5ada6e7949f20c2b720232f75736572732f313334352f666f72756d732f3136343031363931' USING utf8mb4)) OR (id=43 AND deleted_at IS NULL AND plat_name=CONVERT(X'e59095e6b49ee5aebe' USING utf8mb4) AND plat_predict_name=CONVERT(X'e8af97e68385e794bbe6848f' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6f7866657978692e65796378382d76353039342d6d67717866712e776f726b3a31373437372f746f7069632f3434383239392e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e59095e6b49ee5aebe20c2b720e8af97e68385e794bbe6848f20c2b7202f746f7069632f3434383239392e68746d6c' USING utf8mb4)) OR (id=9 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7bd91e7baa2e9ab98e6898b' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313133362e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3135383820c2b720e7bd91e7baa2e9ab98e6898b20c2b7202f69642f313133362e68746d6c' USING utf8mb4)) OR (id=8 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e78bace69da5e78bace5be80' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313134362e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3135383820c2b720e78bace69da5e78bace5be8020c2b7202f69642f313134362e68746d6c' USING utf8mb4)) OR (id=42 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e88194e79b9f' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a59ee7ae97e4b99de88296' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f746675727661612e68306732682d71316530702d6974626566722e776f726b3a31373436362f746f7069632f3530313937362e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e88194e79b9f20c2b720e7a59ee7ae97e4b99de8829620c2b7202f746f7069632f3530313937362e68746d6c' USING utf8mb4)) OR (id=44 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5a4a7e4b889e5b7b4' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b99de88296e4b8ade789b9' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7761796a64626c2e6d773332782d34626867762d767368736d732e776f726b3a31373435352f23616d' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e5a4a7e4b889e5b7b420c2b720e4b99de88296e4b8ade789b920c2b72023616d' USING utf8mb4)) OR (id=16 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e59089e7a5a5e5a48fe5a4a9' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f75736572732f34363432342f666f72756d732f3136333937373932' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e59089e7a5a5e5a48fe5a4a920c2b720232f75736572732f34363432342f666f72756d732f3136333937373932' USING utf8mb4)) OR (id=30 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a78be889b2e5ae9ce4baba' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f666f72756d732f736561726368' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e7a78be889b2e5ae9ce4baba20c2b720232f666f72756d732f736561726368' USING utf8mb4)) OR (id=56 AND deleted_at IS NULL AND plat_name=CONVERT(X'e781b5e89b87e7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b99de88296e4b880e7a081' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7a7373686e6f6b2e6969736d332d653574347a2d6a6c796b6d6f2e776f726b3a31363634342f23616d' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e781b5e89b87e7bd9120c2b720e4b99de88296e4b880e7a08120c2b72023616d' USING utf8mb4)) OR (id=28 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e79bb8e4bfa1e585abe68892' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f75736572732f3133303832372f666f72756d732f3136313039333138' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e79bb8e4bfa1e585abe6889220c2b720232f75736572732f3133303832372f666f72756d732f3136313039333138' USING utf8mb4)) OR (id=33 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e99499e8bf87e781abe8bda6' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f75736572732f323035362f666f72756d732f3136333939393735' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e99499e8bf87e781abe8bda620c2b720232f75736572732f323035362f666f72756d732f3136333939393735' USING utf8mb4)) OR (id=46 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5a4a7e4b88ae6b5b7' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b880e88296e4b880e7a081' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7671796a6e6c75672e71743175362d76716a6a6c2d766b646e7a772e776f726b3a31363635352f' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e5a4a7e4b88ae6b5b720c2b720e4b880e88296e4b880e7a08120c2b7207671796a6e6c75672e71743175362d76716a6a6c2d766b646e7a772e776f726b3a3136363535' USING utf8mb4)) OR (id=14 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5819ce6ada2e6ada6e69caf' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f75736572732f34363036382f666f72756d732f3136343030353233' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5819ce6ada2e6ada6e69caf20c2b720232f75736572732f34363036382f666f72756d732f3136343030353233' USING utf8mb4)) OR (id=60 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e585ade59088e5ae9de585b8e7ab99' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f7a6875616e71752f39383133' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e78bace5aeb620c2b720e585ade59088e5ae9de585b8e7ab9920c2b7202f6172745f7a6875616e71752f39383133' USING utf8mb4)) OR (id=11 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e9a38ee781abe4bdb3e4baba' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313134342f7469642f37372e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3135383820c2b720e9a38ee781abe4bdb3e4baba20c2b7202f7469642f37372e68746d6c' USING utf8mb4)) OR (id=22 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5aeb3e68095e5a688e7a596' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f666f72756d732f3136343031313938' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5aeb3e68095e5a688e7a59620c2b720232f666f72756d732f3136343031313938' USING utf8mb4)) OR (id=54 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e9a9ace78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6ada3e5bca6e5ae9ae79086' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f697566687867722e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3437333532312e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e68a93e9a9ace78e8b20c2b720e6ada3e5bca6e5ae9ae7908620c2b7202f746f7069632f3437333532312e68746d6c' USING utf8mb4)) OR (id=39 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e88194e79b9f' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5b9b6e4b88de981a5e8bf9c' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f646468737675732e68306732682d71316530702d6974626566722e776f726b3a31373436362f746f7069632f3536333637352e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e88194e79b9f20c2b720e5b9b6e4b88de981a5e8bf9c20c2b7202f746f7069632f3536333637352e68746d6c' USING utf8mb4)) OR (id=70 AND deleted_at IS NULL AND plat_name=CONVERT(X'e98791e7899be7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b99de88296e58d81e7a081' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6b64707a65752e656d706f6f2d36707531642d61747462696b2e776f726b2f232f67616c6c65726965732f3136343030343536' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e98791e7899be7bd9120c2b720e4b99de88296e58d81e7a08120c2b720232f67616c6c65726965732f3136343030343536' USING utf8mb4)) OR (id=2 AND deleted_at IS NULL AND plat_name=CONVERT(X'313233e5bc80e5a596' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7baa2e9a29ce799bde58f91' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6a616363646270752e376f616972752d64393274772d667a7467762e776f726b3a31363637372f746f7069632f3332323731362e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'313233e5bc80e5a59620c2b720e7baa2e9a29ce799bde58f9120c2b7202f746f7069632f3332323731362e68746d6c' USING utf8mb4)) OR (id=23 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5b9b4e8bdbbe59cb0e59bbe' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7970626765672e6f336831712d77626471752d6f6e707666632e776f726b3a32313033332f232f666f72756d732f3136343031333734' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5b9b4e8bdbbe59cb0e59bbe20c2b720232f666f72756d732f3136343031333734' USING utf8mb4)) OR (id=6 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e697a0e6958ce69d80e6898b' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313133382f7469642f37372e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3135383820c2b720e697a0e6958ce69d80e6898b20c2b7202f7469642f37372e68746d6c' USING utf8mb4)) OR (id=35 AND deleted_at IS NULL AND plat_name=CONVERT(X'4149e699bae883bde7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'4149e697a0e99499e4b99de88296' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f71626167756768732e6c6a706c712d33697a726c2d6a6e757772752e776f726b3a31363637372f746f7069632f3636313937322e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'4149e699bae883bde7bd9120c2b7204149e697a0e99499e4b99de8829620c2b7202f746f7069632f3636313937322e68746d6c' USING utf8mb4)) OR (id=5 AND deleted_at IS NULL AND plat_name=CONVERT(X'313233e5bc80e5a596' USING utf8mb4) AND plat_predict_name=CONVERT(X'e8a786e5908ce9998ce8b7af' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6a616363646270752e376f616972752d64393274772d667a7467762e776f726b3a31363637372f746f7069632f3231393139302e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'313233e5bc80e5a59620c2b720e8a786e5908ce9998ce8b7af20c2b7202f746f7069632f3231393139302e68746d6c' USING utf8mb4)) OR (id=55 AND deleted_at IS NULL AND plat_name=CONVERT(X'e6beb3e997a8e585b3e4ba91' USING utf8mb4) AND plat_predict_name=CONVERT(X'39e8829638e7a081' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f746d65796c67742e316b6673762d6f707230692d6d6a74767a622e776f726b3a31373435352f23616d' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e6beb3e997a8e585b3e4ba9120c2b72039e8829638e7a08120c2b72023616d' USING utf8mb4)) OR (id=38 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e88194e79b9f' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a587e8bfb9e4b99de88296' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f646468737675732e68306732682d71316530702d6974626566722e776f726b3a31373436362f746f7069632f3530313937342e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e88194e79b9f20c2b720e5a587e8bfb9e4b99de8829620c2b7202f746f7069632f3530313937342e68746d6c' USING utf8mb4)) OR (id=62 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6beb3e997a8e5a49ce6988ee78fa0' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f7a6875616e71752f39383130' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e78bace5aeb620c2b720e6beb3e997a8e5a49ce6988ee78fa020c2b7202f6172745f7a6875616e71752f39383130' USING utf8mb4)) OR (id=76 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b9a0e683afe58fb6e7bc98' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f34363039302f666f72756d732f3136343030353030' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e4b9a0e683afe58fb6e7bc9820c2b720232f75736572732f34363039302f666f72756d732f3136343030353030' USING utf8mb4)) OR (id=29 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a781e4babae6b094e591b3' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313638392f666f72756d732f3136343030353733' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e7a781e4babae6b094e591b320c2b720232f75736572732f313638392f666f72756d732f3136343030353733' USING utf8mb4)) OR (id=58 AND deleted_at IS NULL AND plat_name=CONVERT(X'e781b5e89b87e7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e58d8ae696a4e585abe4b8a4' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f686c69706a69692e6b756477372d34783873302d6d6e6b696a632e776f726b3a31373437372f746f7069632f3632323237382e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e781b5e89b87e7bd9120c2b720e58d8ae696a4e585abe4b8a420c2b7202f746f7069632f3632323237382e68746d6c' USING utf8mb4)) OR (id=47 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5a4a7e4b88ae6b5b7' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5bf83e6858ce6848fe4b9b1' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6e706f6c626d7a2e62646966752d34696b69372d77756a7164662e776f726b3a31373438382f746f7069632f3534383937332e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e5a4a7e4b88ae6b5b720c2b720e5bf83e6858ce6848fe4b9b120c2b7202f746f7069632f3534383937332e68746d6c' USING utf8mb4)) OR (id=67 AND deleted_at IS NULL AND plat_name=CONVERT(X'e799bde5b08fe5a790' USING utf8mb4) AND plat_predict_name=CONVERT(X'e585ace8a5bfe69f94e698af' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6a616363646270752e376f616972752d64393274772d667a7467762e776f726b3a31363637372f746f7069632f3234343735342e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e799bde5b08fe5a79020c2b720e585ace8a5bfe69f94e698af20c2b7202f746f7069632f3234343735342e68746d6c' USING utf8mb4)) OR (id=64 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6beb3e997a8e99381e7b289' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f6773622f38313335' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e78bace5aeb620c2b720e6beb3e997a8e99381e7b28920c2b7202f6172745f6773622f38313335' USING utf8mb4)) OR (id=57 AND deleted_at IS NULL AND plat_name=CONVERT(X'e781b5e89b87e7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4baa1e59ca8e697a6e5a495' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f686c69706a69692e6b756477372d34783873302d6d6e6b696a632e776f726b3a31373437372f746f7069632f3632323135342e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e781b5e89b87e7bd9120c2b720e4baa1e59ca8e697a6e5a49520c2b7202f746f7069632f3632323135342e68746d6c' USING utf8mb4)) OR (id=18 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a4a9e784b6e69ca8e9a9ac' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f363139362f666f72756d732f3136343033393438' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5a4a9e784b6e69ca8e9a9ac20c2b720232f75736572732f363139362f666f72756d732f3136343033393438' USING utf8mb4)) OR (id=1 AND deleted_at IS NULL AND plat_name=CONVERT(X'313233e5bc80e5a596' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5ae9ee58a9be4b99de88296' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7a7868766e6b6a2e37746965682d34373130362d6b686971796c2e776f726b3a31363632322f746f7069632f3138353435342e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'313233e5bc80e5a59620c2b720e5ae9ee58a9be4b99de8829620c2b7202f746f7069632f3138353435342e68746d6c' USING utf8mb4)) OR (id=31 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7babfe4b88ae6999ae9a490' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313337302f666f72756d732f3136343030323831' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e7babfe4b88ae6999ae9a49020c2b720232f75736572732f313337302f666f72756d732f3136343030323831' USING utf8mb4)) OR (id=24 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e69687e58c96e99d92e698a5' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313235312f666f72756d732f3136343032303333' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e69687e58c96e99d92e698a520c2b720232f75736572732f313235312f666f72756d732f3136343032303333' USING utf8mb4)) OR (id=21 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5ada4e88ab3e887aae8b58f' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f3131363138302f666f72756d732f3136343030393838' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5ada4e88ab3e887aae8b58f20c2b720232f75736572732f3131363138302f666f72756d732f3136343030393838' USING utf8mb4)) OR (id=49 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5bca0e69e9ce88081' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7949fe4babae58bbfe8bf91' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6f76626c7169772e67657a63322d646a6c37772d626f61786e652e776f726b3a31373438382f746f7069632f3434383439322e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e5bca0e69e9ce8808120c2b720e7949fe4babae58bbfe8bf9120c2b7202f746f7069632f3434383439322e68746d6c' USING utf8mb4)) OR (id=52 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6a0a9e6a0a9e5a682e7949f' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f776470717665716f2e65666b6472722d637476746d2d6b6b726568782e776f726b3a31363634342f746f7069632f3433383138322e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e6a0a9e6a0a9e5a682e7949f20c2b7202f746f7069632f3433383138322e68746d6c' USING utf8mb4)) OR (id=68 AND deleted_at IS NULL AND plat_name=CONVERT(X'e7baa2e7899be7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e697a0e99499e4b99de88296e78e8b' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f66666630312e39376668773838323667672e636f6d3a383832362f6262732f62627330342e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e7baa2e7899be7bd9120c2b720e697a0e99499e4b99de88296e78e8b20c2b7202f6262732f62627330342e68746d6c' USING utf8mb4)) OR (id=34 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e99988e697a7e98193e5a3ab' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313238312f666f72756d732f3136343034383630' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e99988e697a7e98193e5a3ab20c2b720232f75736572732f313238312f666f72756d732f3136343034383630' USING utf8mb4)) OR (id=74 AND deleted_at IS NULL AND plat_name=CONVERT(X'e99bb7e9948be7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e585a8e7bd91e69c80e7b2bee58786' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f687462726c71622e6f623464712d75713679722d746f736669662e776f726b3a31373436362f746f7069632f3338323337342e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e99bb7e9948be7bd9120c2b720e585a8e7bd91e69c80e7b2bee5878620c2b7202f746f7069632f3338323337342e68746d6c' USING utf8mb4)) OR (id=41 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e88194e79b9f' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a59ee58786e4b99de88296' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f746675727661612e68306732682d71316530702d6974626566722e776f726b3a31373436362f746f7069632f3530313936352e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e88194e79b9f20c2b720e7a59ee58786e4b99de8829620c2b7202f746f7069632f3530313936352e68746d6c' USING utf8mb4)) OR (id=61 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e585ade59088e5bda9e8aebae59d9b' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f7a6875616e71752f39383132' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e78bace5aeb620c2b720e585ade59088e5bda9e8aebae59d9b20c2b7202f6172745f7a6875616e71752f39383132' USING utf8mb4)) OR (id=45 AND deleted_at IS NULL AND plat_name=CONVERT(X'e5a4a7e4b889e5b7b4' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5aea2e4bcbce4ba91e69da5' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f7761796a64626c2e6d773332782d34626867762d767368736d732e776f726b3a31373435352f746f7069632f3436333936392e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e5a4a7e4b889e5b7b420c2b720e5aea2e4bcbce4ba91e69da520c2b7202f746f7069632f3436333936392e68746d6c' USING utf8mb4)) OR (id=69 AND deleted_at IS NULL AND plat_name=CONVERT(X'e98791e7899be7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b99de882963330e7a081' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f656d727064632e74726c666f2d6b6a6861682d7368697674692e776f726b2f232f67616c6c65726965732f3136343030313233' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e98791e7899be7bd9120c2b720e4b99de882963330e7a08120c2b720232f67616c6c65726965732f3136343030313233' USING utf8mb4)) OR (id=51 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e682b2e5a4a9e682afe4baba' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f697566687867722e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3438353534342e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e682b2e5a4a9e682afe4baba20c2b7202f746f7069632f3438353534342e68746d6c' USING utf8mb4)) OR (id=59 AND deleted_at IS NULL AND plat_name=CONVERT(X'e781b5e89b87e7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a68fe6989fe9ab98e785a7' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f686c69706a69692e6b756477372d34783873302d6d6e6b696a632e776f726b3a31373437372f746f7069632f3632323236392e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e781b5e89b87e7bd9120c2b720e7a68fe6989fe9ab98e785a720c2b7202f746f7069632f3632323236392e68746d6c' USING utf8mb4)) OR (id=10 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7be8ee4b8bde4babae7949f' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313134372e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3135383820c2b720e7be8ee4b8bde4babae7949f20c2b7202f69642f313134372e68746d6c' USING utf8mb4)) OR (id=53 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e9a9ace78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4baa1e7be8ae8a1a5e789a2' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f697566687867722e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3433393138302e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e68a93e9a9ace78e8b20c2b720e4baa1e7be8ae8a1a5e789a220c2b7202f746f7069632f3433393138302e68746d6c' USING utf8mb4)) OR (id=17 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e590ace6b5b7' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f726174736561792e61676962616d2d3363353232362d726b7963632e776f726b2f232f75736572732f3130313838362f666f72756d732f3134323433303436' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e590ace6b5b720c2b720232f75736572732f3130313838362f666f72756d732f3134323433303436' USING utf8mb4)) OR (id=37 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e8a7a3e585ade59088e5ae9de585b8' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f716d61757378652e676c3832692d7a786734302d616b7a6a6b642e63796f753a31373435352f23616d' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e8a7a3e585ade59088e5ae9de585b820c2b72023616d' USING utf8mb4)) OR (id=20 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a5bde5a587e4b990e69bb2' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313231362f666f72756d732f3136343034323438' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5a5bde5a587e4b990e69bb220c2b720232f75736572732f313231362f666f72756d732f3136343034323438' USING utf8mb4)) OR (id=63 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6beb3e997a8e5b08fe9b1bce584bf' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6b6b2e3733373739392e63633a313838382f6172745f7a6875616e71752f39383037' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e78bace5aeb620c2b720e6beb3e997a8e5b08fe9b1bce584bf20c2b7202f6172745f7a6875616e71752f39383037' USING utf8mb4)) OR (id=71 AND deleted_at IS NULL AND plat_name=CONVERT(X'e99381e7ae97e79b98' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b883e58fa3e585abe598b4' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6c646172747a6b2e7a6d6c69632d65357977352d68746b6774722e776f726b3a31363637372f746f7069632f3232323635382e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e99381e7ae97e79b9820c2b720e4b883e58fa3e585abe598b420c2b7202f746f7069632f3232323635382e68746d6c' USING utf8mb4)) OR (id=15 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e58fafe68095e9a1b9e993be' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f333330372f666f72756d732f3136343035303330' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e58fafe68095e9a1b9e993be20c2b720232f75736572732f333330372f666f72756d732f3136343035303330' USING utf8mb4)) OR (id=26 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e78bace789b9e889bee78e9b' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313339342f666f72756d732f3136343034343831' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e78bace789b9e889bee78e9b20c2b720232f75736572732f313339342f666f72756d732f3136343034343831' USING utf8mb4)) OR (id=19 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a587e680aae781abe5a198' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f363135362f666f72756d732f3136343031373637' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5a587e680aae781abe5a19820c2b720232f75736572732f363135362f666f72756d732f3136343031373637' USING utf8mb4)) OR (id=7 AND deleted_at IS NULL AND plat_name=CONVERT(X'31353838' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6a5bce997a8e58fa3e68e92' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e313538383733622e636f6d3a313838382f41727469636c652f61725f636f6e74656e742f69642f313133392e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3135383820c2b720e6a5bce997a8e58fa3e68e9220c2b7202f69642f313133392e68746d6c' USING utf8mb4)) OR (id=32 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7bea4e68385e9bc8ee6b2b8' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f3131363135362f666f72756d732f3136343031313134' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e7bea4e68385e9bc8ee6b2b820c2b720232f75736572732f3131363135362f666f72756d732f3136343031313134' USING utf8mb4)) OR (id=25 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e783ade788b1e99d92e698a5' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313537362f666f72756d732f3136343034393132' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e783ade788b1e99d92e698a520c2b720232f75736572732f313537362f666f72756d732f3136343034393132' USING utf8mb4)) OR (id=36 AND deleted_at IS NULL AND plat_name=CONVERT(X'4149e699bae883bde7bd91' USING utf8mb4) AND plat_predict_name=CONVERT(X'4149e699bae883bde58886e69e90' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f71626167756768732e6c6a706c712d33697a726c2d6a6e757772752e776f726b3a31363637372f' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'4149e699bae883bde7bd9120c2b7204149e699bae883bde58886e69e9020c2b72071626167756768732e6c6a706c712d33697a726c2d6a6e757772752e776f726b3a3136363737' USING utf8mb4)) OR (id=105 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7b2bee58786e59b9be88296' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6b6b2e373337373939742e636f6d3a313838382f' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e78bace5aeb620c2b720e7b2bee58786e59b9be8829620c2b7206b6b2e373337373939742e636f6d3a31383838' USING utf8mb4)) OR (id=102 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a4a9e7babfe5ae9de5ae9d' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e373337373939742e636f6d3a313838382f6172745f7a6875616e71752f39383430' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e78bace5aeb620c2b720e5a4a9e7babfe5ae9de5ae9d20c2b7202f6172745f7a6875616e71752f39383430' USING utf8mb4)) OR (id=104 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e69591e4b896e8a782e99fb3' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6b6b2e373337373939742e636f6d3a313838382f6172745f7a6875616e71752f39383338' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e78bace5aeb620c2b720e69591e4b896e8a782e99fb320c2b7202f6172745f7a6875616e71752f39383338' USING utf8mb4)) OR (id=103 AND deleted_at IS NULL AND plat_name=CONVERT(X'e78bace5aeb6' USING utf8mb4) AND plat_predict_name=CONVERT(X'e68aa5e8b4a2e7a59ee7aba5' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6b6b2e373337373939742e636f6d3a313838382f6172745f7a6875616e71752f39383334' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e78bace5aeb620c2b720e68aa5e8b4a2e7a59ee7aba520c2b7202f6172745f7a6875616e71752f39383334' USING utf8mb4)) OR (id=100 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7bab5e6a8aae59b9be88296' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f737665707276682e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3533313830362e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e7bab5e6a8aae59b9be8829620c2b7202f746f7069632f3533313830362e68746d6c' USING utf8mb4)) OR (id=98 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6818de784b6e5a4a7e6829f' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f737665707276682e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3433393231352e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e6818de784b6e5a4a7e6829f20c2b7202f746f7069632f3433393231352e68746d6c' USING utf8mb4)) OR (id=99 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e682b2e5969ce4baa4e99b86' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f737665707276682e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3438353038342e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e682b2e5969ce4baa4e99b8620c2b7202f746f7069632f3438353038342e68746d6c' USING utf8mb4)) OR (id=97 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b880e9a2a6e4b880e7ac91' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f737665707276682e38696776742d65623674762d666c65687a662e776f726b3a31373437372f746f7069632f3531313532382e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e4b880e9a2a6e4b880e7ac9120c2b7202f746f7069632f3531313532382e68746d6c' USING utf8mb4)) OR (id=101 AND deleted_at IS NULL AND plat_name=CONVERT(X'e68a93e7a081e78e8b' USING utf8mb4) AND plat_predict_name=CONVERT(X'e88b8de58ab2e69c89e58a9b' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f776470717665716f2e65666b6472722d637476746d2d6b6b726568782e776f726b3a31363634342f746f7069632f3536303533332e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e68a93e7a081e78e8b20c2b720e88b8de58ab2e69c89e58a9b20c2b7202f746f7069632f3536303533332e68746d6c' USING utf8mb4)) OR (id=107 AND deleted_at IS NULL AND plat_name=CONVERT(X'e88081e5a587e4baba' USING utf8mb4) AND plat_predict_name=CONVERT(X'e59b9be88296e59b9be7a081' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f78696e6b6e626e2e38736167762d7a7473726b2d77696a767a762e776f726b3a31373435352f23616d' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e88081e5a587e4baba20c2b720e59b9be88296e59b9be7a08120c2b72023616d' USING utf8mb4)) OR (id=108 AND deleted_at IS NULL AND plat_name=CONVERT(X'e88081e5a587e4baba' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6b581e6b0b4e59b9be88296' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f78696e6b6e626e2e38736167762d7a7473726b2d77696a767a762e776f726b3a31373435352f746f7069632f3639373932372e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e88081e5a587e4baba20c2b720e6b581e6b0b4e59b9be8829620c2b7202f746f7069632f3639373932372e68746d6c' USING utf8mb4)) OR (id=94 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4bd93e8b4b4e79fb3e8868f' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f32393635332f666f72756d732f3136333730313839' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e4bd93e8b4b4e79fb3e8868f20c2b720232f75736572732f32393635332f666f72756d732f3136333730313839' USING utf8mb4)) OR (id=95 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5a587e680aae6999ae9a490' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313235382f666f72756d732f3136333237303134' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5a587e680aae6999ae9a49020c2b720232f75736572732f313235382f666f72756d732f3136333237303134' USING utf8mb4)) OR (id=96 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e887b3e59ca3e58588e5b888' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3435353731332e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e887b3e59ca3e58588e5b88820c2b7202f746f7069632f3435353731332e68746d6c' USING utf8mb4)) OR (id=83 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e697a0e58f8ce6a392e79083' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f333733332f666f72756d732f3136333232343438' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e697a0e58f8ce6a392e7908320c2b720232f75736572732f333733332f666f72756d732f3136333232343438' USING utf8mb4)) OR (id=85 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e79fade58f91e9b89fe584bf' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f323035352f666f72756d732f3136343030303131' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e79fade58f91e9b89fe584bf20c2b720232f75736572732f323035352f666f72756d732f3136343030303131' USING utf8mb4)) OR (id=77 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b88de5b9b8e585ace59bad' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f333439332f666f72756d732f3136333538303437' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e4b88de5b9b8e585ace59bad20c2b720232f75736572732f333439332f666f72756d732f3136333538303437' USING utf8mb4)) OR (id=84 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6b3bce8bea3e5ad94e6988e' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f32393637312f666f72756d732f3136333038363537' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e6b3bce8bea3e5ad94e6988e20c2b720232f75736572732f32393637312f666f72756d732f3136333038363537' USING utf8mb4)) OR (id=86 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a0b4e697a7e58d8fe4bc9a' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f33303132352f666f72756d732f3136333339393333' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e7a0b4e697a7e58d8fe4bc9a20c2b720232f75736572732f33303132352f666f72756d732f3136333339393333' USING utf8mb4)) OR (id=92 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e9a1bae4bb8ee5bcbae9a38e' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3631343936382e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e9a1bae4bb8ee5bcbae9a38e20c2b7202f746f7069632f3631343936382e68746d6c' USING utf8mb4)) OR (id=87 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4b88de8bf9ce58d83e9878c' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3438353234392e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e4b88de8bf9ce58d83e9878c20c2b7202f746f7069632f3438353234392e68746d6c' USING utf8mb4)) OR (id=89 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5b9b4e88081e889b2e8a1b0' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3539363137392e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e5b9b4e88081e889b2e8a1b020c2b7202f746f7069632f3539363137392e68746d6c' USING utf8mb4)) OR (id=90 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e6ada5e8b083e4b880e887b4' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3538373535352e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e6ada5e8b083e4b880e887b420c2b7202f746f7069632f3538373535352e68746d6c' USING utf8mb4)) OR (id=91 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e7a0b4e697a7e69c88e896aa' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3639313433312e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e7a0b4e697a7e69c88e896aa20c2b7202f746f7069632f3639313433312e68746d6c' USING utf8mb4)) OR (id=88 AND deleted_at IS NULL AND plat_name=CONVERT(X'e585ade59088e5ae9de585b8' USING utf8mb4) AND plat_predict_name=CONVERT(X'e4bb81e4b989e5909be5ad90' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6f6b6b677674782e77693474382d377837617a2d71616d6271772e63796f753a31373438382f746f7069632f3437343634302e68746d6c' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e585ade59088e5ae9de585b820c2b720e4bb81e4b989e5909be5ad9020c2b7202f746f7069632f3437343634302e68746d6c' USING utf8mb4)) OR (id=93 AND deleted_at IS NULL AND plat_name=CONVERT(X'e6beb3e997a8e5a4a9e7a9ba' USING utf8mb4) AND plat_predict_name=CONVERT(X'e69da8e8bf9be5bf83e6b0b4' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d6d2e3733373739392e63633a313838382f6172745f6773622f38313432' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'e6beb3e997a8e5a4a9e7a9ba20c2b720e69da8e8bf9be5bf83e6b0b420c2b7202f6172745f6773622f38313432' USING utf8mb4)) OR (id=79 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e5aeb3e68095e5bcbae5b0bc' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f323235362f666f72756d732f3136343031393237' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e5aeb3e68095e5bcbae5b0bc20c2b720232f75736572732f323235362f666f72756d732f3136343031393237' USING utf8mb4)) OR (id=80 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e78bace789b9e4b896e4bba3' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313236322f666f72756d732f3136343035303337' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e78bace789b9e4b896e4bba320c2b720232f75736572732f313236322f666f72756d732f3136343035303337' USING utf8mb4)) OR (id=78 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e594afe4b880e5bcbae9a38e' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f313433312f666f72756d732f3136343034343030' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e594afe4b880e5bcbae9a38e20c2b720232f75736572732f313433312f666f72756d732f3136343034343030' USING utf8mb4)) OR (id=81 AND deleted_at IS NULL AND plat_name=CONVERT(X'3137e59bbee5ba93' USING utf8mb4) AND plat_predict_name=CONVERT(X'e798a6e5bcb1e4bd9ce59381' USING utf8mb4) AND BINARY plat_web_url=CONVERT(X'68747470733a2f2f6d686f6c6d61622e33697766702d757033326f2d686366616b712e776f726b3a32313031312f232f75736572732f323633382f666f72756d732f3136343035313937' USING utf8mb4) AND BINARY plat_url_display=CONVERT(X'3137e59bbee5ba9320c2b720e798a6e5bcb1e4bd9ce5938120c2b720232f75736572732f323633382f666f72756d732f3136343035313937' USING utf8mb4));

-- ========== 段B 信号灵敏度档位 ==========
USE lottery;

INSERT INTO conf_system_setting (setting_key, setting_value, updated_by)
VALUES ('insight_sensitivity', 'standard', NULL)
ON DUPLICATE KEY UPDATE setting_key = setting_key;

-- ========== 段C 规则组扩展 + 18 条规则（当前配置值） ==========
USE lottery;

-- 规则组枚举扩展（omission/streak 为一期原有组）
ALTER TABLE conf_insight_rule
  MODIFY COLUMN rule_group ENUM('omission','streak','consensus','turning','compound','calendar','backtest') NOT NULL;

INSERT INTO conf_insight_rule (rule_key, rule_group, category, label, threshold, enabled, sort_order)
VALUES
  ('omission.number','omission','number','号码遗漏',120,1,10),
  ('omission.zodiac','omission','zodiac','生肖遗漏',30,1,20),
  ('omission.color','omission','color','波色遗漏',15,1,30),
  ('omission.head','omission','head','头数遗漏',15,1,40),
  ('omission.tail','omission','tail','尾数遗漏',35,1,50),
  ('omission.wuxing','omission','wuxing','五行遗漏',15,1,60),
  ('omission.size','omission','size','大小遗漏',10,1,70),
  ('omission.parity','omission','parity','单双遗漏',10,1,80),
  ('streak.hit','streak',NULL,'平台连中',20,1,90),
  ('streak.miss','streak',NULL,'平台连断',4,1,100),
  ('consensus.hot','consensus','hot','共识极热·被荐占比(%)',88,1,110),
  ('consensus.cold','consensus','cold','共识极冷·被荐占比(%)',70,1,120),
  ('consensus.divergence','consensus','divergence','派系分歧·高低派差(百分点)',45,1,130),
  ('turning.deviation','turning','winrate','胜率火热·正偏离(百分点)',20,1,140),
  ('turning.deviation.cliff','turning','cliff','胜率断崖·负偏离(百分点)',45,1,145),
  ('compound.omission','compound','compound','复合遗漏·二元组合(期)',100,1,150),
  ('calendar.position','calendar','position','位置遗漏·正码/特码位(期)',15,1,160),
  ('backtest.stoploss','backtest','stoploss','倍投熔断·占本金(%)',20,1,170)
ON DUPLICATE KEY UPDATE label = VALUES(label), threshold = VALUES(threshold), enabled = VALUES(enabled), sort_order = VALUES(sort_order);

-- ========== 段D 灵敏度档位边界 ==========
USE lottery;

INSERT INTO conf_system_setting (setting_key, setting_value, updated_by)
VALUES ('insight_grade_bounds',
        '{"low":{"watch":90,"high":130},"standard":{"watch":75,"high":110},"high":{"watch":50,"high":100}}',
        NULL)
ON DUPLICATE KEY UPDATE setting_key = setting_key;

-- ========== 段E 重点关注 Tab 与阈值设置权限（不默认授权） ==========
USE lottery;

INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES
  ('overview.insights.overview', 'overview.insights', '总览',     NULL, 'tab',    'business', 21, 1, 1),
  ('overview.insights.omission', 'overview.insights', '遗漏信号', NULL, 'tab',    'business', 22, 1, 1),
  ('overview.insights.streak',   'overview.insights', '平台连势', NULL, 'tab',    'business', 23, 1, 1),
  ('overview.insights.consensus','overview.insights', '群体智能', NULL, 'tab',    'business', 24, 1, 1),
  ('overview.insights.turning',  'overview.insights', '平台拐点', NULL, 'tab',    'business', 25, 1, 1),
  ('overview.insights.compound', 'overview.insights', '复合遗漏', NULL, 'tab',    'business', 26, 1, 1),
  ('overview.insights.calendar', 'overview.insights', '日历效应', NULL, 'tab',    'business', 27, 1, 1),
  ('overview.insights.backtest', 'overview.insights', '策略回测', NULL, 'tab',    'business', 28, 1, 1),
  ('overview.insights.settings', 'overview.insights', '阈值设置', NULL, 'action', 'business', 85, 1, 1)
ON DUPLICATE KEY UPDATE title = VALUES(title);

-- 核验
SELECT rule_key, rule_group, label, threshold, enabled, sort_order FROM conf_insight_rule ORDER BY sort_order;
SELECT setting_key, setting_value FROM conf_system_setting WHERE setting_key IN ('insight_sensitivity','insight_grade_bounds');
SELECT id, code, title, menu_type, sort_order FROM conf_menu WHERE parent_code = 'overview.insights' ORDER BY sort_order;
