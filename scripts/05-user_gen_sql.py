# -*- coding: utf-8 -*-
"""
05-user_gen_sql.py —— 根据配置文件生成“用户账号”的 SQL（密码用 bcrypt 哈希，SQL 里没有明文）。

配置：scripts/05-user_config.json（账号、密码、角色等，说明见该文件里的 _说明）
输出：默认写到 config 的 output_dir/output_file；已存在则不覆盖，自动写成 -v2、-v3 ...
特点：
  - 生成的是 INSERT ... ON DUPLICATE KEY UPDATE：登录名已存在就更新，不存在就新增，可重复执行
  - 只生成 SQL，不连数据库；执行 SQL 由你自己用 mysql 命令行完成
  - 登录名唯一性按“不区分大小写”检查（和表的排序规则一致）

用法（在任意目录均可）：
  python scripts/05-user_gen_sql.py                       # 用默认配置
  python scripts/05-user_gen_sql.py --config my.json      # 指定配置
  python scripts/05-user_gen_sql.py --out D:\\x\\u.sql      # 指定输出文件（已存在也会覆盖，请注意）
  python scripts/05-user_gen_sql.py --print               # 只打印到屏幕，不写文件
依赖：pip install bcrypt
退出码：0 成功；2 配置有误或缺少依赖
"""
import argparse
import json
import os
import re
import sys
from datetime import datetime

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
DEFAULT_CONFIG = os.path.join(SCRIPT_DIR, '05-user_config.json')

ROLES = ('super_admin', 'admin', 'user')
SOURCES = ('self', 'admin', 'system')
STATUSES = (0, 1, 2, 3)
HASH_RE = re.compile(r'^\$2[aby]\$\d{2}\$[./A-Za-z0-9]{53}$')   # bcrypt 哈希固定 60 位
NAME_RE = re.compile(r'^[A-Za-z0-9_\u4e00-\u9fa5.@-]+$')         # 字母数字下划线、中文、. @ -


def die(msg):
    print('[错误] ' + msg)
    sys.exit(2)


def sql_str(v):
    """转成 SQL 字符串字面量；None -> NULL"""
    if v is None or v == '':
        return 'NULL'
    return "'" + str(v).replace('\\', '\\\\').replace("'", "''") + "'"


def load_config(path):
    if not os.path.exists(path):
        die('找不到配置文件: %s' % path)
    try:
        with open(path, encoding='utf-8-sig') as f:
            return json.load(f)
    except ValueError as e:
        die('配置文件不是合法的 JSON: %s' % e)


def to_flag(v, name, who):
    if v in (0, 1, True, False):
        return int(v)
    die('%s: %s 只能是 0 或 1' % (who, name))


def normalize(cfg):
    """校验并整理账号列表，返回 [dict]"""
    users = cfg.get('users')
    if not isinstance(users, list) or not users:
        die('配置里的 users 必须是非空数组')
    table = cfg.get('table', 'conf_user_account')
    if not re.match(r'^[A-Za-z0-9_]+$', table):
        die('table 名不合法: %r' % table)
    db = cfg.get('database', 'lottery')
    if not re.match(r'^[A-Za-z0-9_]+$', db):
        die('database 名不合法: %r' % db)
    default_src = cfg.get('default_register_source', 'admin')
    if default_src not in SOURCES:
        die('default_register_source 必须是 %s' % '/'.join(SOURCES))

    out, seen = [], {}
    for i, u in enumerate(users, 1):
        who = '第 %d 个账号' % i
        name = u.get('username')
        if not isinstance(name, str) or not name.strip():
            die('%s: username 不能为空' % who)
        name = name.strip()
        who = '账号 %s' % name
        if len(name) > 50:
            die('%s: username 超过 50 个字符' % who)
        if not NAME_RE.match(name):
            die('%s: username 只允许字母、数字、下划线、中文、. @ -' % who)
        key = name.lower()
        if key in seen:
            die('%s: 登录名与第 %d 个账号重复（不区分大小写）' % (who, seen[key]))
        seen[key] = i

        role = u.get('role', 'user')
        if role not in ROLES:
            die('%s: role 必须是 %s' % (who, '/'.join(ROLES)))
        status = u.get('status', 1)
        if status not in STATUSES:
            die('%s: status 必须是 0/1/2/3' % who)
        builtin = to_flag(u.get('is_builtin', 0), 'is_builtin', who)
        must = to_flag(u.get('must_change_pwd', 1), 'must_change_pwd', who)
        src = u.get('register_source', default_src)
        if src not in SOURCES:
            die('%s: register_source 必须是 %s' % (who, '/'.join(SOURCES)))
        # 与表约束一致，提前拦住
        if key == 'admin' and role != 'super_admin':
            die('%s: 登录名 admin 必须是 super_admin' % who)
        if builtin and role != 'super_admin':
            die('%s: 内置账号(is_builtin=1)必须是 super_admin' % who)

        pw, ph = u.get('password'), u.get('password_hash')
        if bool(pw) == bool(ph):
            die('%s: password 和 password_hash 必须二选一（且不能都空）' % who)
        if ph and not HASH_RE.match(ph):
            die('%s: password_hash 不是合法的 bcrypt 哈希（应以 $2b$ 开头、共 60 位）' % who)
        if pw:
            if len(pw.encode('utf-8')) > 72:
                die('%s: bcrypt 只支持 72 字节以内的密码，当前 %d 字节' % (who, len(pw.encode('utf-8'))))
        out.append(dict(username=name, password=pw, password_hash=ph, role=role, status=status,
                        is_builtin=builtin, must_change_pwd=must, register_source=src,
                        nickname=u.get('nickname'), email=u.get('email'), phone=u.get('phone'),
                        remark=u.get('remark')))
    return db, table, out


def hash_passwords(users, rounds):
    try:
        import bcrypt
    except ImportError:
        die('缺少依赖 bcrypt，请先执行: pip install bcrypt')
    for u in users:
        if u['password']:
            u['password_hash'] = bcrypt.hashpw(u['password'].encode('utf-8'),
                                               bcrypt.gensalt(rounds=rounds)).decode('ascii')
            # 自检：刚生成的哈希必须能校验通过
            assert bcrypt.checkpw(u['password'].encode('utf-8'), u['password_hash'].encode('ascii'))


def build_sql(db, table, users, cfg_path):
    cols = ('username, password_hash, password_changed_at, nickname, email, phone, role, status, '
            'is_builtin, must_change_pwd, register_source, remark')
    L = ['-- ==============================================================================',
         '-- 用户账号初始化（由 scripts/05-user_gen_sql.py 生成，请勿手改；要改请改 05-user_config.json 后重新生成）',
         '-- 生成时间：%s    账号数：%d    配置：%s' % (datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
                                               len(users), os.path.basename(cfg_path)),
         '-- 说明：',
         '--   * 密码只以 bcrypt 哈希保存，本文件没有明文；哈希属于凭据，请妥善保管，不要提交到公开仓库。',
         '--   * INSERT ... ON DUPLICATE KEY UPDATE：登录名已存在则更新密码/角色/状态等，不存在则新增，可重复执行。',
         '--   * 前置：已执行 lottery_01-建库建表(DDL).sql（%s 表已存在）。' % table,
         '-- 执行：mysql --default-character-set=utf8mb4 -uroot -p < "<本文件>"',
         '-- ==============================================================================',
         '', 'SET NAMES utf8mb4;', 'USE %s;' % db, '']
    rows = []
    for u in users:
        rows.append('  (%s, %s, NOW(), %s, %s, %s, %s, %d, %d, %d, %s, %s)' % (
            sql_str(u['username']), sql_str(u['password_hash']), sql_str(u['nickname']),
            sql_str(u['email']), sql_str(u['phone']), sql_str(u['role']), u['status'],
            u['is_builtin'], u['must_change_pwd'], sql_str(u['register_source']), sql_str(u['remark'])))
    L.append('INSERT INTO %s (%s) VALUES' % (table, cols))
    L.append(',\n'.join(rows))
    L.append('ON DUPLICATE KEY UPDATE')
    L.append('  password_hash = VALUES(password_hash), password_changed_at = VALUES(password_changed_at),')
    L.append('  nickname = VALUES(nickname), email = VALUES(email), phone = VALUES(phone),')
    L.append('  role = VALUES(role), status = VALUES(status), is_builtin = VALUES(is_builtin),')
    L.append('  must_change_pwd = VALUES(must_change_pwd), remark = VALUES(remark),')
    L.append('  login_fail_count = 0, locked_until = NULL;')
    L += ['', '-- 检查：下面应列出本次的账号，hash_len 都是 60',
          "SELECT id, username, role, status, is_builtin, must_change_pwd, LENGTH(password_hash) AS hash_len "
          "FROM %s WHERE username IN (%s) ORDER BY id;" % (table, ', '.join(sql_str(u['username']) for u in users)), '']
    return '\n'.join(L)


def next_free(path):
    """已存在则返回 -v2、-v3 ... 的新路径，不覆盖旧文件"""
    if not os.path.exists(path):
        return path
    stem, ext = os.path.splitext(path)
    n = 2
    while os.path.exists('%s-v%d%s' % (stem, n, ext)):
        n += 1
    return '%s-v%d%s' % (stem, n, ext)


def main():
    ap = argparse.ArgumentParser(description='根据 05-user_config.json 生成用户账号 SQL')
    ap.add_argument('--config', default=DEFAULT_CONFIG, help='配置文件路径')
    ap.add_argument('--out', help='输出文件（指定后不做 -vN 防覆盖，已存在会被覆盖）')
    ap.add_argument('--print', dest='to_screen', action='store_true', help='只打印不写文件')
    a = ap.parse_args()

    cfg = load_config(a.config)
    db, table, users = normalize(cfg)
    rounds = cfg.get('bcrypt_rounds', 12)
    if not isinstance(rounds, int) or not 4 <= rounds <= 15:
        die('bcrypt_rounds 必须是 4~15 的整数（推荐 12）')
    weak = [u['username'] for u in users if u['password'] and len(u['password']) < 8]
    hash_passwords(users, rounds)
    sql = build_sql(db, table, users, a.config)

    for w in weak:
        print('[提醒] 账号 %s 的密码少于 8 位，属于弱密码，上线前请修改' % w)
    if a.to_screen:
        print(sql)
        return
    if a.out:
        path = a.out
    else:
        base = cfg.get('output_dir', '.')
        base = base if os.path.isabs(base) else os.path.normpath(os.path.join(SCRIPT_DIR, base))
        path = next_free(os.path.join(base, cfg.get('output_file', 'lottery_user-账号初始化.sql')))
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        f.write(sql)
    print('已生成 %s（%d 个账号）' % (path, len(users)))
    for u in users:
        print('  %-10s %-12s status=%d%s' % (u['username'], u['role'], u['status'], '  内置' if u['is_builtin'] else ''))


if __name__ == '__main__':
    main()
