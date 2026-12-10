-- lottery_26-权限细化-挑码工具与自动采集.sql
-- 目标：
--   1) 挑码工具：新增 3 个页内 Tab 权限 + 比对方案操作权限
--   2) 自动采集：新增 手动采集 / 挂起区 Tab，细分立即采集、试采、编辑数据源、
--      批量开启/关闭、全量打标、试采筛选结果、挂起区操作、清理历史等操作权限
--   3) 旧权限 execute / retry / config 停用，并把已有授权回填到新权限，避免升级后失权
-- 幂等：菜单用 ON DUPLICATE KEY UPDATE；授权用 INSERT IGNORE；停用用 UPDATE。

SET NAMES utf8mb4;
USE lottery;

-- ------------------------------------------------------------
-- 一、挑码工具：3 个 Tab + 比对方案
-- ------------------------------------------------------------
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `menu_scope`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('admin.picker.pick',     'admin.picker', '挑码工具', NULL, 'tab',    'business', 10, 1, 1),
  ('admin.picker.schemes',  'admin.picker', '收藏方案', NULL, 'tab',    'business', 20, 1, 1),
  ('admin.picker.organize', 'admin.picker', '号码整理', NULL, 'tab',    'business', 30, 1, 1),
  ('admin.picker.compare',  'admin.picker', '比对方案', NULL, 'action', 'business', 40, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code`=VALUES(`parent_code`), `title`=VALUES(`title`), `path`=VALUES(`path`),
  `menu_type`=VALUES(`menu_type`), `menu_scope`=VALUES(`menu_scope`),
  `sort_order`=VALUES(`sort_order`), `status`=VALUES(`status`), `mobile_visible`=VALUES(`mobile_visible`);

-- ------------------------------------------------------------
-- 二、自动采集：5 个 Tab + 细分操作
-- ------------------------------------------------------------
INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `menu_scope`, `sort_order`, `status`, `mobile_visible`)
VALUES
  -- Tab
  ('system.autofetch.monitor',             'system.autofetch', '采集监控',        NULL, 'tab',    'business', 10,  1, 1),
  ('system.autofetch.sources',             'system.autofetch', '数据源',          NULL, 'tab',    'business', 20,  1, 1),
  ('system.autofetch.run',                 'system.autofetch', '手动采集',        NULL, 'tab',    'business', 30,  1, 1),
  ('system.autofetch.pending',             'system.autofetch', '挂起区',          NULL, 'tab',    'business', 40,  1, 1),
  ('system.autofetch.logs',                'system.autofetch', '任务日志',        NULL, 'tab',    'business', 50,  1, 1),
  -- 采集监控
  ('system.autofetch.monitor.run',         'system.autofetch', '立即采集',        NULL, 'action', 'business', 10,  1, 0),
  ('system.autofetch.monitor.schedule',    'system.autofetch', '定时调度设置',    NULL, 'action', 'business', 20,  1, 0),
  -- 数据源
  ('system.autofetch.sources.api',         'system.autofetch', '单个数据源接口获取', NULL, 'action', 'business', 30, 1, 0),
  ('system.autofetch.sources.test',        'system.autofetch', '试采',            NULL, 'action', 'business', 40,  1, 0),
  ('system.autofetch.sources.edit',        'system.autofetch', '编辑数据源',      NULL, 'action', 'business', 50,  1, 0),
  ('system.autofetch.sources.batchOn',     'system.autofetch', '批量开启',        NULL, 'action', 'business', 60,  1, 0),
  ('system.autofetch.sources.batchOff',    'system.autofetch', '批量关闭',        NULL, 'action', 'business', 70,  1, 0),
  ('system.autofetch.sources.tag',         'system.autofetch', '全量打标',        NULL, 'action', 'business', 80,  1, 0),
  ('system.autofetch.sources.testBatch',   'system.autofetch', '试采筛选结果',    NULL, 'action', 'business', 90,  1, 0),
  -- 挂起区 / 任务日志
  ('system.autofetch.pending.operate',     'system.autofetch', '挂起区操作',      NULL, 'action', 'business', 100, 1, 0),
  ('system.autofetch.logs.cleanup',        'system.autofetch', '清理90天前历史',  NULL, 'action', 'business', 110, 1, 0)
ON DUPLICATE KEY UPDATE
  `parent_code`=VALUES(`parent_code`), `title`=VALUES(`title`), `path`=VALUES(`path`),
  `menu_type`=VALUES(`menu_type`), `menu_scope`=VALUES(`menu_scope`),
  `sort_order`=VALUES(`sort_order`), `status`=VALUES(`status`), `mobile_visible`=VALUES(`mobile_visible`);

-- ------------------------------------------------------------
-- 三、停用旧的粗粒度操作权限（保留行与历史授权，仅不再生效/展示）
--     execute → 立即采集 / 试采 / 手动采集 / 挂起区操作
--     config  → 数据源编辑与批量操作 / 定时调度 / 清理历史
--     retry   → 原菜单遗留，代码未使用
-- ------------------------------------------------------------
UPDATE `conf_menu`
   SET `status` = 0
 WHERE `code` IN (
   'system.autofetch.execute',
   'system.autofetch.retry',
   'system.autofetch.config'
 );

-- ------------------------------------------------------------
-- 四、回填已有授权（只影响手工配置过权限的用户；未配置过的按角色默认自动获得新权限）
-- ------------------------------------------------------------
-- 4.1 挑码工具：原来只有页面权限 → 回填全部 4 个新权限
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.user_id, p.code, um.created_by
  FROM `conf_user_menu` um
 CROSS JOIN (
   SELECT 'admin.picker.pick' AS code UNION ALL
   SELECT 'admin.picker.schemes' UNION ALL
   SELECT 'admin.picker.organize' UNION ALL
   SELECT 'admin.picker.compare'
 ) p
 WHERE um.menu_code = 'admin.picker';

-- 4.2 自动采集 · execute 持有者 → 立即采集 / 试采 / 试采筛选结果 / 手动采集 / 挂起区操作
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.user_id, p.code, um.created_by
  FROM `conf_user_menu` um
 CROSS JOIN (
   SELECT 'system.autofetch.monitor.run' AS code UNION ALL
   SELECT 'system.autofetch.sources.test' UNION ALL
   SELECT 'system.autofetch.sources.testBatch' UNION ALL
   SELECT 'system.autofetch.run' UNION ALL
   SELECT 'system.autofetch.pending.operate'
 ) p
 WHERE um.menu_code = 'system.autofetch.execute';

-- 4.3 自动采集 · config 持有者 → 数据源接口/试采/编辑/批量/打标 + 定时调度 + 清理历史
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.user_id, p.code, um.created_by
  FROM `conf_user_menu` um
 CROSS JOIN (
   SELECT 'system.autofetch.sources.api' AS code UNION ALL
   SELECT 'system.autofetch.sources.edit' UNION ALL
   SELECT 'system.autofetch.sources.batchOn' UNION ALL
   SELECT 'system.autofetch.sources.batchOff' UNION ALL
   SELECT 'system.autofetch.sources.tag' UNION ALL
   SELECT 'system.autofetch.monitor.schedule' UNION ALL
   SELECT 'system.autofetch.logs.cleanup'
 ) p
 WHERE um.menu_code = 'system.autofetch.config';

-- 4.4 自动采集 · monitor 持有者 → 挂起区 Tab（原来挂起区 Tab 用的是 monitor 权限）
INSERT IGNORE INTO `conf_user_menu` (`user_id`, `menu_code`, `created_by`)
SELECT um.user_id, 'system.autofetch.pending', um.created_by
  FROM `conf_user_menu` um
 WHERE um.menu_code = 'system.autofetch.monitor';

-- 4.5 自动采集 · sources 持有者 → 数据源 Tab 保持；原 sources + config 才能改，这里不额外授予操作