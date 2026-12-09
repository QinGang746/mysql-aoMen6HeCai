-- ============================================================
-- lottery_18 预测决策并入重点关注·系统版（Tab 分类重构）
-- 内容：
--   1) 预测决策 8 个 Tab 的 parent_code 由 system.decision 改挂 system.insights
--      （权限码不变，已有授权不丢；前端按 开奖侧/预测侧/信号侧/工具侧 分类展示）
--   2) 停用独立页面 system.decision（status=0，保留行；路由重定向到 /system/insights）
-- 说明：分类是前端视觉分组，不新增菜单码；每个视图仍单独授权。日历效应 Tab 已在系统版下。
-- 幂等：重复执行安全。
-- 回滚：
--   UPDATE conf_menu SET parent_code='system.decision' WHERE code LIKE 'system.decision.%' AND menu_type='tab';
--   UPDATE conf_menu SET status=1 WHERE code='system.decision';
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

UPDATE conf_menu SET parent_code = 'system.insights'
 WHERE code LIKE 'system.decision.%' AND menu_type = 'tab';

UPDATE conf_menu SET status = 0 WHERE code = 'system.decision';