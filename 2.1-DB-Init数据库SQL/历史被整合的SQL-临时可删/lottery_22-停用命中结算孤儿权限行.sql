-- ==============================================================================
-- lottery_22 停用「命中结算」孤儿权限行
-- 背景：conf_menu 中 system.insights.settle（parent=system.insights, menu_type=tab, path=NULL）
--   为历史整合 SQL 遗留的权限行，前端系统版 VIEWS 无对应 tab，属"有权限行、无界面"。
--   命中结算实际由后端 settlePendingRecords() 开奖后自动执行，无需独立页。
-- 处理：status=0 停用（保留行与授权痕迹，权限树/侧边栏不再显示）；幂等可重复执行。
-- 回滚：UPDATE conf_menu SET status=1 WHERE code='system.insights.settle';
-- ==============================================================================
SET NAMES utf8mb4;
USE lottery;

UPDATE conf_menu SET status = 0 WHERE code = 'system.insights.settle';

-- 验证：应返回 status=0
SELECT code, title, parent_code, menu_type, status FROM conf_menu WHERE code = 'system.insights.settle';