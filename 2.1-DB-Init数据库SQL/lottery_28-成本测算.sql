-- lottery_28-成本测算.sql
-- 1) 新建 conf_bet_calc_row：按用户保存「加入测算」的行（信号 / 收藏方案 / 手动）
-- 2) 新增「重点关注-新版 → 工具侧 → 成本测算」Tab 权限 system.decision.cost
-- 说明：不新增操作权限；来源页「测算」列的显隐统一由该 Tab 权限控制。

SET NAMES utf8mb4;
USE lottery;

CREATE TABLE IF NOT EXISTS `conf_bet_calc_row` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `user_id` bigint unsigned NOT NULL,
  `source_type` enum('signal','scheme','manual') NOT NULL,
  `source_key` varchar(160) NOT NULL,
  `source_name` varchar(255) NOT NULL DEFAULT '',
  `payload_json` longtext NOT NULL,
  `calc_date` date NOT NULL,
  `stake` decimal(10,2) NOT NULL DEFAULT 10.00,
  `odds` decimal(6,2) NOT NULL DEFAULT 42.00,
  `bet_mode` enum('buy','kill') NOT NULL DEFAULT 'buy',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_user_source` (`user_id`, `source_type`, `source_key`),
  KEY `idx_user_date` (`user_id`, `calc_date`),
  KEY `idx_date` (`calc_date`),
  KEY `idx_created` (`created_at`),
  CONSTRAINT `fk_bc_user` FOREIGN KEY (`user_id`) REFERENCES `conf_user_account` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='成本测算行（信号/收藏方案/手动）';

INSERT INTO `conf_menu`
  (`code`, `parent_code`, `title`, `path`, `menu_type`, `menu_scope`, `sort_order`, `status`, `mobile_visible`)
VALUES
  ('system.decision.cost', 'system.insights', '成本测算', NULL, 'tab', 'system', 60, 1, 1)
ON DUPLICATE KEY UPDATE
  `parent_code`=VALUES(`parent_code`), `title`=VALUES(`title`), `path`=VALUES(`path`),
  `menu_type`=VALUES(`menu_type`), `menu_scope`=VALUES(`menu_scope`),
  `sort_order`=VALUES(`sort_order`), `status`=VALUES(`status`), `mobile_visible`=VALUES(`mobile_visible`);