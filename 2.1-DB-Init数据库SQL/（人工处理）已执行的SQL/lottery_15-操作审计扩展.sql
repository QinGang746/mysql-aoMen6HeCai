-- ============================================================
-- lottery_19 操作审计扩展：业务模块增删改留痕 + 审计筛选
-- 内容：
--   1) conf_user_action_log 加 module 列（业务模块，用于筛选）+ 索引
--   2) 回填存量记录的 module：登录检查处置类→login-check，菜单/系统授权/会话有效期→system
-- 配套代码：预测数据/开奖同步/用户管理/权限配置/平台信息 的增删改接口写入审计（module 分别为
--   prediction/draw/user/permission/platform），action 形如 PRED_CREATE/PRED_UPDATE/PRED_DELETE/
--   PRED_IMPORT/DRAW_SYNC/USER_CREATE/USER_UPDATE/USER_DELETE/PERM_SAVE/PLAT_CREATE/PLAT_UPDATE/PLAT_DELETE。
-- 幂等：条件加列 / 条件回填，重复执行安全。
-- 回滚：
--   ALTER TABLE conf_user_action_log DROP COLUMN module;
-- ============================================================
SET NAMES utf8mb4;
USE lottery;

SET @has_module := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = 'lottery' AND TABLE_NAME = 'conf_user_action_log' AND COLUMN_NAME = 'module'
);
SET @ddl := IF(@has_module = 0,
  'ALTER TABLE conf_user_action_log ADD COLUMN module VARCHAR(32) NULL COMMENT ''业务模块'' AFTER action',
  'SELECT ''module column exists, skip'' AS msg');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_idx := (
  SELECT COUNT(*) FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = 'lottery' AND TABLE_NAME = 'conf_user_action_log' AND INDEX_NAME = 'idx_module'
);
SET @ddl2 := IF(@has_idx = 0,
  'ALTER TABLE conf_user_action_log ADD INDEX idx_module (module)',
  'SELECT ''idx_module exists, skip'' AS msg');
PREPARE stmt2 FROM @ddl2;
EXECUTE stmt2;
DEALLOCATE PREPARE stmt2;

-- 回填存量 module
UPDATE conf_user_action_log SET module = 'login-check'
 WHERE module IS NULL AND action IN ('KICK_SESSION','UNLOCK','RESET_FAIL','CLEANUP');
UPDATE conf_user_action_log SET module = 'system'
 WHERE module IS NULL AND action IN ('MENU_SCOPE','SYSTEM_GRANT','SESSION_TTL');