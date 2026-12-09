-- 系统管理 · 系统自检
-- 1) 运行记录表；2) 菜单（仅写 conf_menu，system 敏感级，不默认授权）
CREATE TABLE IF NOT EXISTS conf_selfcheck_run (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  trigger_type VARCHAR(16) NOT NULL DEFAULT 'manual' COMMENT 'manual / schedule / ci',
  status VARCHAR(16) NOT NULL COMMENT 'passed / warning / failed / running',
  total INT UNSIGNED NOT NULL DEFAULT 0,
  passed INT UNSIGNED NOT NULL DEFAULT 0,
  warned INT UNSIGNED NOT NULL DEFAULT 0,
  failed INT UNSIGNED NOT NULL DEFAULT 0,
  skipped INT UNSIGNED NOT NULL DEFAULT 0,
  duration_ms INT UNSIGNED NOT NULL DEFAULT 0,
  app_env VARCHAR(32) DEFAULT NULL,
  app_version VARCHAR(64) DEFAULT NULL,
  report_json LONGTEXT DEFAULT NULL COMMENT '检查明细 JSON',
  operator_id BIGINT UNSIGNED DEFAULT NULL,
  started_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  finished_at DATETIME DEFAULT NULL,
  PRIMARY KEY (id),
  KEY idx_started (started_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='系统自检运行记录';

INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES ('system.selfcheck', 'group.system', '系统自检', '/system/selfcheck', 'item', 'system', 90, 1, 1)
ON DUPLICATE KEY UPDATE
  parent_code = VALUES(parent_code),
  title = VALUES(title),
  path = VALUES(path),
  menu_type = VALUES(menu_type),
  menu_scope = 'system',
  status = 1,
  mobile_visible = 1;
