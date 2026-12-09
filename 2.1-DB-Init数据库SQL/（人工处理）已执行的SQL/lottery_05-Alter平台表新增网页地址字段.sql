-- ==============================================================================
-- platform_info：新增 3 个字段并回填数据
--   1) plat_web_url      平台网页地址：完整可访问的 http(s) 链接（对应 prediction_record.url_target）
--   2) plat_url_display  URL 展示给用户看的地址：页面显示文本，可能不是完整链接（对应 prediction_record.url_display）
--   3) source_sheet      来源 sheet：与 prediction_record.source_sheet 一致（如 9肖-精选版）
-- 位置：都加在 plat_url_name 之后。
-- 可重复执行：列已存在时自动跳过；回填语句每次执行都会重新计算（幂等）。
-- 执行：mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_05-Alter平台表新增网页地址字段.sql"
--
-- source_sheet 的回填口径（重要）：
--   关联：prediction_record.channel_name = platform_info.plat_predict_name
--         同时要求 prediction_record.platform_name = platform_info.plat_name ——
--         因为 “九肖一码”（抓码王/灵蛇网）、“害怕妈祖”（17图库/铁算盘）这两个栏目名在两个平台下都有，
--         只用栏目名会串到别的平台。
--   取值：同一平台+栏目对应 121 个组合中有 40 个跨多个 sheet（如某平台先在 9肖-普通版01、后进 9肖-精选版），
--         只能放一个值，这里取“最近一期记录所在”的 sheet（按该 sheet 下最大 draw_date 比较，并列再按记录数）。
--         如需改成“记录数最多”或保留多值，告诉我就改。
-- ==============================================================================

USE lottery;

DROP PROCEDURE IF EXISTS _p_add_plat_cols;
DELIMITER //
CREATE PROCEDURE _p_add_plat_cols()
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
                 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'platform_info' AND COLUMN_NAME = 'plat_web_url') THEN
    ALTER TABLE platform_info
      ADD COLUMN plat_web_url VARCHAR(500) NULL
        COMMENT '平台网页地址（完整可访问的 http(s) 链接，对应 prediction_record.url_target）' AFTER plat_url_name;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
                 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'platform_info' AND COLUMN_NAME = 'plat_url_display') THEN
    ALTER TABLE platform_info
      ADD COLUMN plat_url_display VARCHAR(500) NULL
        COMMENT 'URL 展示给用户看的地址（页面显示文本，可能不是完整链接，对应 prediction_record.url_display）' AFTER plat_web_url;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
                 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'platform_info' AND COLUMN_NAME = 'source_sheet') THEN
    ALTER TABLE platform_info
      ADD COLUMN source_sheet VARCHAR(40) NULL
        COMMENT '来源 sheet（与 prediction_record.source_sheet 一致，如 9肖-精选版）；跨多个 sheet 时取最近一期所在的那个' AFTER plat_url_display;
  END IF;
END//
DELIMITER ;
CALL _p_add_plat_cols();
DROP PROCEDURE _p_add_plat_cols;

-- 回填 source_sheet：同平台同栏目取最近一期所在的 sheet
UPDATE platform_info p
  JOIN (
    SELECT platform_name, channel_name, source_sheet
    FROM (
      SELECT platform_name, channel_name, source_sheet,
             ROW_NUMBER() OVER (PARTITION BY platform_name, channel_name
                                ORDER BY MAX(draw_date) DESC, COUNT(*) DESC, source_sheet) AS rn
      FROM prediction_record
      GROUP BY platform_name, channel_name, source_sheet
    ) t
    WHERE t.rn = 1
  ) s ON s.platform_name = p.plat_name AND s.channel_name = p.plat_predict_name
SET p.source_sheet = s.source_sheet;

-- 检查 1：列位置（应看到 plat_url_name、plat_web_url、plat_url_display、source_sheet 依次排列）
SELECT ORDINAL_POSITION AS pos, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COLUMN_COMMENT
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'platform_info'
ORDER BY ORDINAL_POSITION;

-- 检查 2：回填覆盖率（source_sheet 为空的行应为 0）
SELECT COUNT(*) AS 平台行数,
       SUM(source_sheet IS NOT NULL) AS 已补全,
       SUM(source_sheet IS NULL) AS 未补全_应为0,
       SUM(plat_web_url IS NOT NULL) AS 有网页地址,
       SUM(plat_url_display IS NOT NULL) AS 有展示地址
FROM platform_info;

-- 检查 3：source_sheet 分布
SELECT source_sheet AS 来源sheet, COUNT(*) AS 平台数
FROM platform_info GROUP BY source_sheet ORDER BY 平台数 DESC;
