-- ==============================================================================
-- lottery_21 分类/名称联动·历史记录清洗
-- 背景：source_sheet(分类)/platform_name/channel_name 冗余存于 prediction_record 与 conf_fetch_pending。
--   历史版本改平台信息时只联动名称、不联动分类，导致改分类后历史记录留在旧分类、新分类 tab 看不到。
--   代码已修复（保存时联动分类）；本文件清洗存量错位数据。
-- 幂等：只更新与 platform_info 不一致的行，重复执行安全（第二次 affected=0）。
-- 执行：人工确认后执行；事务包裹可回滚。
-- ==============================================================================
SET NAMES utf8mb4;
USE lottery;

START TRANSACTION;

-- 预测记录：分类/平台名/栏目名 与平台信息对齐
UPDATE prediction_record p
  JOIN platform_info i ON i.id = p.platform_id AND i.deleted_at IS NULL
   SET p.source_sheet = i.source_sheet,
       p.platform_name = i.plat_name,
       p.channel_name = i.plat_predict_name
 WHERE p.deleted_at IS NULL
   AND (p.source_sheet <> i.source_sheet
        OR p.platform_name <> i.plat_name
        OR p.channel_name <> i.plat_predict_name);

-- 挂起区：同口径对齐（避免落库时写回旧分类）
UPDATE conf_fetch_pending f
  JOIN platform_info i ON i.id = f.platform_id AND i.deleted_at IS NULL
   SET f.source_sheet = i.source_sheet,
       f.platform_name = i.plat_name,
       f.channel_name = i.plat_predict_name
 WHERE f.source_sheet <> i.source_sheet
    OR f.platform_name <> i.plat_name
    OR f.channel_name <> i.plat_predict_name;

COMMIT;

-- 验证：应为 0 行
SELECT COUNT(*) mismatch FROM prediction_record p
  JOIN platform_info i ON i.id = p.platform_id AND i.deleted_at IS NULL
 WHERE p.deleted_at IS NULL AND p.source_sheet <> i.source_sheet;