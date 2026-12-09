-- ==============================================================================
-- 用户账号初始化（由 scripts/user_gen_sql.py 生成，请勿手改；要改请改 user_config.json 后重新生成）
-- 生成时间：2026-11-10 17:34:39    账号数：4    配置：user_config.json
-- 说明：
--   * 密码只以 bcrypt 哈希保存，本文件没有明文；哈希属于凭据，请妥善保管，不要提交到公开仓库。
--   * INSERT ... ON DUPLICATE KEY UPDATE：登录名已存在则更新密码/角色/状态等，不存在则新增，可重复执行。
--   * 前置：已执行 lottery_01-建库建表(DDL).sql（conf_user_account 表已存在）。
-- 执行：mysql --default-character-set=utf8mb4 -uroot -p < "<本文件>"
-- ==============================================================================

SET NAMES utf8mb4;
USE lottery;

INSERT INTO conf_user_account (username, password_hash, password_changed_at, nickname, email, phone, role, status, is_builtin, must_change_pwd, register_source, remark) VALUES
  ('admin', '$2b$12$eGt6KZMFhkRGgk3sH1F.Pep/BJBJX5B2/TyOKpq2SZYQrwc0NB7he', NOW(), '超级管理员', NULL, NULL, 'super_admin', 1, 1, 1, 'system', '系统内置超级管理员'),
  ('刚总', '$2b$12$wNZOKycfpB7zpoyle1P/z.E3cmi7kuxMZRWZDyRLkDb4D1Lh9IU4u', NOW(), '刚总', NULL, NULL, 'super_admin', 1, 1, 1, 'admin', '系统内置'),
  ('小猪', '$2b$12$Gt1gCKroltJs/syiFhem1.LWcpcIMu4/YKHr8IanLZnJzL.rU/K1u', NOW(), '小猪', NULL, NULL, 'admin', 1, 0, 1, 'admin', '手工创建'),
  ('刘大漂亮', '$2b$12$VVT1uHPnmGY1gF6i8avB2O6ltbz5OBtg10uEWqvIlJoF2g3SiB0z2', NOW(), '刘大漂亮', NULL, NULL, 'user', 1, 0, 1, 'admin', '手工创建')
ON DUPLICATE KEY UPDATE
  password_hash = VALUES(password_hash), password_changed_at = VALUES(password_changed_at),
  nickname = VALUES(nickname), email = VALUES(email), phone = VALUES(phone),
  role = VALUES(role), status = VALUES(status), is_builtin = VALUES(is_builtin),
  must_change_pwd = VALUES(must_change_pwd), remark = VALUES(remark),
  login_fail_count = 0, locked_until = NULL;

-- 检查：下面应列出本次的账号，hash_len 都是 60
SELECT id, username, role, status, is_builtin, must_change_pwd, LENGTH(password_hash) AS hash_len FROM conf_user_account WHERE username IN ('admin', '刚总', '小猪', '刘大漂亮') ORDER BY id;
