-- 数据维护 · 挑码工具：新增页面菜单（不自动授权，按项目约定由权限配置手工勾选）
SET NAMES utf8mb4;
USE lottery;

INSERT INTO conf_menu (code, parent_code, title, path, menu_type, menu_scope, sort_order, status, mobile_visible)
VALUES ('admin.picker', 'group.admin', '挑码工具', '/admin/picker', 'item', 'business', 35, 1, 1)
ON DUPLICATE KEY UPDATE
  parent_code = VALUES(parent_code),
  title = VALUES(title),
  path = VALUES(path),
  menu_scope = VALUES(menu_scope),
  sort_order = VALUES(sort_order),
  status = VALUES(status),
  mobile_visible = VALUES(mobile_visible);
