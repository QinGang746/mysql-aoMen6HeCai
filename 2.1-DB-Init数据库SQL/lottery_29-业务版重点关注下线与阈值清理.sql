-- ==============================================================================
-- lottery_29 业务版「重点关注」下线与阈值表清理
-- 背景：业务版 /insights（菜单 overview.insights，8 Tab）与系统版 /system/insights
--   长期双轨维护，页面/API/阈值表两份。决策：收敛为一套，以系统版
--   （conf_insight_rule_sys）为准，业务版整体下线。
-- 处理：
--   1) 停用 conf_menu 中 overview.insights 及其页内 tab/action（status=0，
--      保留行与授权痕迹，参照 lottery_22 先例；权限树/侧边栏自动消失）；
--   2) 清空 conf_insight_rule（业务版阈值规则，18 行，系统版用
--      conf_insight_rule_sys 完全独立，不受影响）；
--   3) 删除业务版 KV：insight_sensitivity / insight_grade_bounds
--      （系统版 sys_insight_* 键不动）。
--   conf_user_menu / conf_user_menu_log 授权行保留（菜单停用后自动失效，可回滚）。
-- 备份：backups/insights-biz-offline-backup-2026-12-11.json（执行前已生成）。
-- 回滚：见文件末尾「回滚脚本」注释段。
-- 幂等：可重复执行。
-- ==============================================================================
SET NAMES utf8mb4;
USE lottery;

-- 1) 停用业务版菜单及页内子项（1 item + 8 tab + 2 action = 11 行）
UPDATE `conf_menu`
   SET `status` = 0
 WHERE `code` = 'overview.insights'
    OR `parent_code` = 'overview.insights';

-- 2) 清空业务版阈值规则表（表结构保留，系统版 conf_insight_rule_sys 不动）
DELETE FROM `conf_insight_rule`;

-- 3) 删除业务版灵敏度/档位 KV（系统版 sys_insight_* 不动）
DELETE FROM `conf_system_setting`
 WHERE `setting_key` IN ('insight_sensitivity', 'insight_grade_bounds');

-- ---------------- 验证 ----------------
-- 应全部为 status=0：
SELECT `code`, `title`, `menu_type`, `status` FROM `conf_menu`
 WHERE `code` = 'overview.insights' OR `parent_code` = 'overview.insights' ORDER BY `sort_order`;
-- 应为 0：
SELECT COUNT(*) AS rule_rows FROM `conf_insight_rule`;
-- 应为空：
SELECT `setting_key`, `setting_value` FROM `conf_system_setting`
 WHERE `setting_key` IN ('insight_sensitivity', 'insight_grade_bounds');
-- 系统版不受影响（应仍有 19 行 / 2 个 sys_ 键）：
SELECT COUNT(*) AS sys_rule_rows FROM `conf_insight_rule_sys`;
SELECT `setting_key` FROM `conf_system_setting` WHERE `setting_key` LIKE 'sys_insight%';

-- ---------------- 回滚脚本（需要时手动执行）----------------
-- UPDATE conf_menu SET status=1 WHERE code='overview.insights' OR parent_code='overview.insights';
-- INSERT INTO conf_insight_rule (...) VALUES (...);  -- 从备份 JSON 恢复 18 行
-- INSERT INTO conf_system_setting (setting_key, setting_value) VALUES
--   ('insight_sensitivity','...'),('insight_grade_bounds','...');  -- 从备份 JSON 恢复
