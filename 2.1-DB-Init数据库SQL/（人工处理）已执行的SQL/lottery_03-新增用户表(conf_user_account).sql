-- ==============================================================================
-- 用户账号表 conf_user_account：平台账号的登录与注册，三种角色
--   super_admin 超级管理员（内置账号 admin）／ admin 管理员 ／ user 普通用户
-- 前置：已执行 lottery_01-建库建表(DDL).sql（库 lottery 已存在）。
-- 执行：mysql --default-character-set=utf8mb4 -uroot -p < "lottery_03-新增用户表(conf_user_account).sql"
-- 可重复执行：建表用 IF NOT EXISTS，内置 admin 用 NOT EXISTS 判断，不会重复插入。
--
-- 安全约定（应用层必须遵守）：
--   * password_hash 只存哈希（推荐 bcrypt / argon2，哈希串里已含算法和盐），绝不存明文。
--   * 内置 admin 初始 password_hash 为空、status=2（待激活）：此时无法登录，
--     必须由应用的“初始化/重置密码”流程设置密码后才能用；本文件不含任何默认密码。
--   * 内置账号（is_builtin=1）不允许删除、停用、降级——表里只做了“admin 必须是超级管理员”的约束，
--     其余规则请在应用层校验。
-- ==============================================================================

USE lottery;

CREATE TABLE IF NOT EXISTS conf_user_account (
  id                BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT COMMENT '主键',

  -- ===== 登录凭证 =====
  username          VARCHAR(50)       NOT NULL COMMENT '登录名，全库唯一（不区分大小写：Admin 与 admin 视为同一个）',
  password_hash     VARCHAR(255)      NULL     COMMENT '密码哈希（bcrypt/argon2），绝不存明文；NULL=尚未设置密码，不能登录',
  password_changed_at DATETIME        NULL     COMMENT '最后一次修改密码时间',
  must_change_pwd   TINYINT UNSIGNED  NOT NULL DEFAULT 0 COMMENT '下次登录是否必须改密码：1-是, 0-否',

  -- ===== 角色与状态 =====
  role              ENUM('super_admin','admin','user') NOT NULL DEFAULT 'user'
                                      COMMENT '角色：super_admin-超级管理员, admin-管理员, user-普通用户',
  status            TINYINT UNSIGNED  NOT NULL DEFAULT 1
                                      COMMENT '状态：0-禁用, 1-正常, 2-待激活(未设密码或待审核), 3-锁定(多次输错密码)',
  is_builtin        TINYINT UNSIGNED  NOT NULL DEFAULT 0 COMMENT '是否系统内置账号：1-是（不可删除/停用/降级）, 0-否',

  -- ===== 个人资料 =====
  nickname          VARCHAR(50)       NULL     COMMENT '昵称/显示名',
  email             VARCHAR(100)      NULL     COMMENT '邮箱，唯一（可为空，空值不参与唯一判断）',
  phone             VARCHAR(20)       NULL     COMMENT '手机号，唯一（可为空）',

  -- ===== 注册与登录追踪 =====
  register_source   ENUM('self','admin','system') NOT NULL DEFAULT 'self'
                                      COMMENT '注册来源：self-自助注册, admin-管理员创建, system-系统内置',
  register_ip       VARCHAR(45)       NULL     COMMENT '注册时 IP（兼容 IPv6，最长 45 字符）',
  last_login_at     DATETIME          NULL     COMMENT '最近登录时间',
  last_login_ip     VARCHAR(45)       NULL     COMMENT '最近登录 IP',
  login_fail_count  TINYINT UNSIGNED  NOT NULL DEFAULT 0 COMMENT '连续登录失败次数（登录成功清零）',
  locked_until      DATETIME          NULL     COMMENT '锁定到何时；NULL 或早于当前时间表示未锁定',

  -- ===== 通用字段 =====
  remark            VARCHAR(255)      NULL     COMMENT '备注',
  created_by        BIGINT UNSIGNED   NULL     COMMENT '创建人（conf_user_account.id）；自助注册/系统内置为 NULL',
  created_at        DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  updated_at        DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '修改时间',
  deleted_at        DATETIME          NULL     COMMENT '软删除时间（NULL=未删除）；删除后登录名仍被占用',

  PRIMARY KEY (id),
  UNIQUE KEY uk_username (username),
  UNIQUE KEY uk_email (email),
  UNIQUE KEY uk_phone (phone),
  KEY idx_role_status (role, status),
  CONSTRAINT chk_user_status  CHECK (status IN (0, 1, 2, 3)),
  CONSTRAINT chk_user_flags   CHECK (must_change_pwd IN (0, 1) AND is_builtin IN (0, 1)),
  -- 登录名 admin 必须是超级管理员，不能被改成别的角色，也不能被普通账号占用
  CONSTRAINT chk_admin_is_super CHECK (username <> 'admin' OR role = 'super_admin'),
  -- 内置账号必须是超级管理员
  CONSTRAINT chk_builtin_is_super CHECK (is_builtin = 0 OR role = 'super_admin')
) ENGINE=InnoDB COMMENT='用户账号表（平台登录/注册，超级管理员/管理员/普通用户）';

-- 内置超级管理员 admin：无密码、待激活，设置密码前不能登录
INSERT INTO conf_user_account
  (username, nickname, role, status, is_builtin, must_change_pwd, register_source, remark)
SELECT 'admin', '超级管理员', 'super_admin', 2, 1, 1, 'system',
       '系统内置超级管理员；password_hash 为空，需先通过应用的初始化流程设置密码后才能登录'
WHERE NOT EXISTS (SELECT 1 FROM conf_user_account WHERE username = 'admin');
