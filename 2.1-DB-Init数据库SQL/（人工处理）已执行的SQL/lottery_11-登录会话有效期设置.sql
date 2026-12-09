-- 登录会话有效期设置（默认 7 天，可在登录检查页调整）
-- 只影响之后的新登录；已创建会话的 expires_at 不会被重写
SET NAMES utf8mb4;
USE lottery;

CREATE TABLE IF NOT EXISTS `conf_system_setting` (
  `setting_key` varchar(64) NOT NULL COMMENT '设置键',
  `setting_value` varchar(255) NOT NULL COMMENT '设置值',
  `updated_by` bigint unsigned DEFAULT NULL COMMENT '最后修改人 conf_user_account.id',
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`setting_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='系统运行参数';

INSERT INTO `conf_system_setting` (`setting_key`, `setting_value`)
VALUES ('session_ttl_days', '7')
ON DUPLICATE KEY UPDATE `setting_key` = VALUES(`setting_key`);

SELECT `setting_key`, `setting_value`, `updated_by`, `updated_at`
FROM `conf_system_setting`
WHERE `setting_key` = 'session_ttl_days';
