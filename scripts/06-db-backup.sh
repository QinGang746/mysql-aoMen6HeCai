#!/usr/bin/env bash
# =============================================================================
#  qgTest 澳门看板 · 数据库备份脚本（在服务器上执行）
# -----------------------------------------------------------------------------
#  位置：由 06-db-backup.ps1 上传到服务器的临时目录后运行，一般不手动执行。
#        手动执行：bash 06-db-backup.sh [--check]
#
#  功能：用 mysqldump 把指定库导成 .sql，输出到 QG_REMOTE_DIR，
#        并打印 REMOTE_FILE / REMOTE_SIZE / SHA256 供本机下载校验。
#
#  参数（都由本机脚本用环境变量传入，均可缺省）：
#    QG_REMOTE_DIR      服务器上的临时输出目录（默认 /tmp/qgtest-db-backup）
#    QG_STAMP           文件名时间戳（默认当前时间 yyyyMMdd-HHmmss）
#    QG_DB_HOST/PORT/NAME
#    QG_DB_ENV_FILE     未提供 QG_CRED_FILE 时，从这个 .env.local 读 DB_USER/DB_PASSWORD
#    QG_CRED_FILE       本机上传的临时凭据文件（--defaults-extra-file，权限 600）
#    QG_MYSQL_HOME      MySQL 安装目录（找不到 mysql/mysqldump 时兜底）
#    QG_DUMP_OPTIONS    mysqldump 额外参数（按空格拆分，值里不要带空格）
#
#  说明：
#    - 命令行不出现数据库密码：优先用 QG_CRED_FILE，其次读 .env.local 后临时生成
#      600 权限凭据文件；脚本退出时删除自己生成的/传入的凭据文件。
#    - 先写 .part，成功且非空才改名，失败自动删除半成品。
#    - --check 只验证连接并打印版本/表数量，不导出。
# =============================================================================

set -uo pipefail

REMOTE_DIR="${QG_REMOTE_DIR:-/tmp/qgtest-db-backup}"
STAMP="${QG_STAMP:-$(date +%Y%m%d-%H%M%S)}"
DB_HOST="${QG_DB_HOST:-127.0.0.1}"
DB_PORT="${QG_DB_PORT:-3306}"
DB_NAME="${QG_DB_NAME:-lottery}"
DB_ENV_FILE="${QG_DB_ENV_FILE:-}"
MYSQL_HOME="${QG_MYSQL_HOME:-/usr/qgTest/1.1.0-Mysql8.4.13}"
DUMP_OPTIONS="${QG_DUMP_OPTIONS:---single-transaction --quick --routines --triggers --no-tablespaces}"
CRED_FILE="${QG_CRED_FILE:-}"
PART_FILE=""
CHECK=0
[ "${1:-}" = "--check" ] && CHECK=1

say()  { printf '%s\n' "$*"; }
info() { printf '      %s\n' "$*"; }
ok()   { printf '      [OK] %s\n' "$*"; }
warn() { printf '      [提示] %s\n' "$*"; }
err()  { printf '[错误] %s\n' "$*" >&2; }

cleanup() {
  [ -n "$PART_FILE" ] && [ -f "$PART_FILE" ] && rm -f "$PART_FILE"
  # 无论是本机上传的还是本脚本生成的，运行结束都清理凭据
  if [ -n "$CRED_FILE" ] && [ -f "$CRED_FILE" ]; then rm -f "$CRED_FILE"; fi
  return 0
}
trap cleanup EXIT INT TERM

die() { err "$*"; exit 1; }

find_bin() { # find_bin 名称 候选路径...
  local name="$1"; shift
  local p
  p="$(command -v "$name" 2>/dev/null || true)"
  [ -n "$p" ] && { printf '%s' "$p"; return 0; }
  for p in "$@"; do [ -x "$p" ] && { printf '%s' "$p"; return 0; }; done
  return 1
}

env_value() { # env_value KEY
  local key="$1" v=""
  [ -n "$DB_ENV_FILE" ] && [ -f "$DB_ENV_FILE" ] || return 1
  v="$(grep -E "^[[:space:]]*$key[[:space:]]*=" "$DB_ENV_FILE" | tail -n 1 | cut -d= -f2-)"
  v="${v%$'\r'}"
  v="${v#\"}"; v="${v%\"}"
  v="${v#\'}"; v="${v%\'}"
  printf '%s' "$v"
}

cnf_escape() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }

write_cred_file() { # write_cred_file user password host port
  CRED_FILE="$(mktemp "${TMPDIR:-/tmp}/qgtest-my.XXXXXX")" || die "无法创建临时凭据文件"
  chmod 600 "$CRED_FILE"
  {
    printf '[client]\n'
    printf 'user="%s"\n'     "$(cnf_escape "$1")"
    printf 'password="%s"\n' "$(cnf_escape "$2")"
    printf 'host="%s"\n'     "$(cnf_escape "$3")"
    printf 'port="%s"\n'     "$(cnf_escape "$4")"
  } >"$CRED_FILE"
}

# ------------------------------ 数据库连接 ----------------------------------
MYSQL_BIN="$(find_bin mysql "$MYSQL_HOME/bin/mysql" /usr/local/mysql/bin/mysql /usr/bin/mysql)" \
  || die "找不到 mysql 客户端（可配置 db.mysqlHome）"
MYSQLDUMP_BIN="$(find_bin mysqldump "$MYSQL_HOME/bin/mysqldump" /usr/local/mysql/bin/mysqldump /usr/bin/mysqldump)" \
  || die "找不到 mysqldump（可配置 db.mysqlHome）"

CRED_ARGS=()
if [ -n "$CRED_FILE" ]; then
  [ -f "$CRED_FILE" ] || die "凭据文件不存在：$CRED_FILE"
  CRED_ARGS=(--defaults-extra-file="$CRED_FILE")
else
  # 本机没传密码时，回退读取项目 .env.local
  u="$(env_value DB_USER || true)"; u="${u:-root}"
  p="$(env_value DB_PASSWORD || true)"
  h="$(env_value DB_HOST || true)"; h="${h:-$DB_HOST}"
  pt="$(env_value DB_PORT || true)"; pt="${pt:-$DB_PORT}"
  write_cred_file "$u" "$p" "$h" "$pt"
  CRED_ARGS=(--defaults-extra-file="$CRED_FILE")
  info "使用 $DB_ENV_FILE 里的数据库账号：$u@$h:$pt"
fi

say "      服务器 MySQL : $DB_HOST:$DB_PORT （mysqldump: $MYSQLDUMP_BIN）"
say "      目标库       : $DB_NAME"

# ------------------------------ 连接检查 ------------------------------------
DB_VERSION="$("$MYSQL_BIN" "${CRED_ARGS[@]}" --default-character-set=utf8mb4 -N -B -e "SELECT VERSION()" 2>/dev/null)" \
  || die "数据库连接失败（$DB_HOST:$DB_PORT，库 $DB_NAME）。请检查账号密码/权限"
TABLES="$("$MYSQL_BIN" "${CRED_ARGS[@]}" --default-character-set=utf8mb4 -N -B \
  -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${DB_NAME//\'/\'\'}'" 2>/dev/null || echo 0)"
ok "数据库连接正常：MySQL $DB_VERSION，$DB_NAME 共 $TABLES 张表"
printf 'DB_VERSION=%s\n' "$DB_VERSION"
printf 'TABLES=%s\n' "$TABLES"

if [ "$CHECK" = 1 ]; then
  ok "检查完成（--check，不导出）"
  exit 0
fi

# ------------------------------ 导出 ----------------------------------------
mkdir -p "$REMOTE_DIR" || die "无法创建输出目录 $REMOTE_DIR"
chmod 700 "$REMOTE_DIR" 2>/dev/null || true

OUT="$REMOTE_DIR/lottery-dump-$STAMP.sql"
PART_FILE="$OUT.part"
ERR_FILE="$REMOTE_DIR/dump-error-$STAMP.log"
rm -f "$PART_FILE"

info "开始 mysqldump（参数：$DUMP_OPTIONS）..."
# DUMP_OPTIONS 需要按空格拆分成多个参数
# shellcheck disable=SC2086
"$MYSQLDUMP_BIN" "${CRED_ARGS[@]}" --default-character-set=utf8mb4 $DUMP_OPTIONS \
  "$DB_NAME" >"$PART_FILE" 2>"$ERR_FILE"
DUMP_RC=$?
if [ "$DUMP_RC" -ne 0 ]; then
  [ -s "$ERR_FILE" ] && tail -n 20 "$ERR_FILE" | sed 's/^/      /'
  err "mysqldump 失败（exit $DUMP_RC）"
  exit 1
fi

[ -s "$PART_FILE" ] || die "导出文件为空，已放弃"
chmod 600 "$PART_FILE" 2>/dev/null || true
mv -f "$PART_FILE" "$OUT" || die "重命名导出文件失败"
rm -f "$ERR_FILE"

SIZE="$(wc -c <"$OUT" | tr -d ' ')"
if command -v sha256sum >/dev/null 2>&1; then
  SHA="$(sha256sum "$OUT" | awk '{print $1}')"
elif command -v openssl >/dev/null 2>&1; then
  SHA="$(openssl dgst -sha256 "$OUT" | awk '{print $NF}')"
else
  SHA=""
fi
[ -n "$SHA" ] || warn "服务器没有 sha256sum/openssl，本机将只计算本地哈希"

ok "导出完成：$OUT（$((${SIZE:-0} / 1024 / 1024)) MB）"
printf 'REMOTE_FILE=%s\n' "$OUT"
printf 'REMOTE_SIZE=%s\n' "$SIZE"
printf 'SHA256=%s\n' "$SHA"
