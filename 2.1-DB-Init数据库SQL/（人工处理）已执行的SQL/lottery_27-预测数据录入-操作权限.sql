-- lottery_27-预测数据录入-操作权限.sql
-- 目标：把「预测数据（录入）」的操作权限细化，新增：
--   导出 CSV / 补默认值 / 更新结果
-- 原有权限保留：
--   admin.predictions.import      Excel 导入
--   admin.predictions.edit        新增/编辑/删除
--   admin.predictions.export      导出 HTML
-- 回填：原来 CSV 与 HTML 共用 export，补默认值/更新结果共用 edit；升级后按旧授权补新权限，避免失权。

SET NAMES utf8mb4;
USE lottery;

-- 一、新增操作权限
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `menu_scope`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('admin.predictions.csv',         'admin.predictions', '导出 CSV', NULL, 'action', 'business', 30, 1, 0),
  ('admin.predictions.fillDefault', 'admin.predictions', '补默认值', NULL, 'action', 'business', 40, 1, 0),
  ('admin.predictions.recalc',      'admin.predictions', '更新结果', NULL, 'action', 'business', 50, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code`=VALUES(`parent_code`), `title`=VALUES(`title`), `path`=VALUES(`path`),
  `menu_type`=VALUES(`menu_type`), `menu_scope`=VALUES(`menu_scope`),
  `sort_order`=VALUES(`sort_order`), `status`=VALUES(`status`), `mobile_visible`=VALUES(`mobile_visible`);

-- 二、回填已有授权
-- 2.1 原来有「导出 HTML」的用户 → 同时补「导出 CSV」
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.user_id, 'admin.predictions.csv', um.created_by
  FROM `conf_user_menu` um
 WHERE um.menu_code = 'admin.predictions.export';

-- 2.2 原来有「预测数据维护」的用户 → 同时补「补默认值」「更新结果」
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.user_id, p.code, um.created_by
  FROM `conf_user_menu` um
 CROSS JOIN (
   SELECT 'admin.predictions.fillDefault' AS code UNION ALL
   SELECT 'admin.predictions.recalc'
 ) p
 WHERE um.menu_code = 'admin.predictions.edit';