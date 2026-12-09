#!/usr/bin/env bash
# =============================================================================
#  qgTest 澳门看板 · 服务器一键升级脚本
# -----------------------------------------------------------------------------
#  位置：上传到服务器 /usr/qgTest/qgTest-upgrade.sh 后运行
#        ssh root@服务器 "bash /usr/qgTest/qgTest-upgrade.sh"
#
#  功能：
#    1) 执行 /usr/qgTest/qgTest-files 下的 .sql（按文件名自然排序），
#       单个文件执行成功才移动到 executed/，失败则留在原地并停止。
#    2) 升级代码包：默认取 /usr/qgTest/qgTest-upgradePacks 里最新的 zip，
#       也可以从列表里手动选。
#    3) 按《数据看板项目-部署踩坑与升级手册》的顺序执行：
#       备份(.env.local + 数据库 + 源码) -> 停 pm2 -> 执行 SQL -> 换源码
#       -> （依赖变了才）npm ci -> next build --webpack -> pm2 restart -> 验证
#    4) 任一步失败不启动新版本，可一键回滚到 qgTest-backup 里的源码包。
#    5) 升级成功后，把用过的 zip 从 qgTest-upgradePacks 移动到 execute_release/ 归档。
#       所有目录都可在 02-server-upgrade.config.json 的 paths 里配置（不同服务器路径不同），
#       本机脚本会以 QG_* 环境变量传给服务器脚本；服务器上直接跑时也可自己 export。
#
#  用法：
#    bash 02-server-upgrade.sh               交互菜单
#    bash 02-server-upgrade.sh --auto        完整升级，自动选最新 zip、不询问
#    bash 02-server-upgrade.sh --sql-only    只执行 SQL
#    bash 02-server-upgrade.sh --code-only   只升级代码
#    bash 02-server-upgrade.sh --zip <file>  指定 zip
#    bash 02-server-upgrade.sh --status      查看当前状态
#    bash 02-server-upgrade.sh --rollback    回滚（菜单选备份包）
#
#  说明：
#    - 数据库连接优先读项目 .env.local（DB_USER/DB_PASSWORD/...），
#      连不上时再交互输入（密码不回显；也可用 MYSQL_CLI_USER / MYSQL_CLI_PASSWORD 环境变量）。
#    - pm2 / npm / 构建按“项目目录属主”身份执行：属主不是当前用户时自动 sudo -u 切换
#      （本项目服务器上 aomen 跑在 admin 用户的 pm2 里，root 的 pm2 是空的）。
#    - 默认跳过文件名匹配 ^query_ 的 SQL（只读校验脚本），不会被当成升级脚本执行/移动；
#      需要执行时用 QG_SQL_SKIP_PATTERN='' 或 QG_SQL_INCLUDE_ALL=1。
#    - 所有输出同时写入 /usr/qgTest/qgTest-backup/logs/upgrade-时间戳.log
#    - 路径都可用 QG_ 开头环境变量覆盖，见下方“路径配置”。
# =============================================================================

set -uo pipefail

# ------------------------------ 路径配置 ------------------------------------
APP_BASE="${QG_BASE:-/usr/qgTest}"
PROJECT="${QG_PROJECT:-$APP_BASE/2.1.0-aoMenProduct}"
BACKUP_DIR="${QG_BACKUP:-$APP_BASE/qgTest-backup}"
SQL_DIR="${QG_SQL_DIR:-$APP_BASE/qgTest-files}"
SQL_DONE="${QG_SQL_DONE:-$SQL_DIR/executed}"
PACK_DIR="${QG_PACK_DIR:-$APP_BASE/qgTest-upgradePacks}"
PACK_DONE="${QG_PACK_DONE:-$PACK_DIR/execute_release}"
MYSQL_HOME="${QG_MYSQL_HOME:-$APP_BASE/1.1.0-Mysql8.4.13}"
PM2_NAME="${QG_PM2_NAME:-aomen}"
APP_PORT="${QG_PORT:-3000}"
HEAP_MB="${QG_HEAP:-1000}"
SWAP_SIZE="${QG_SWAP_SIZE:-2G}"
VERIFY_USER="${QG_VERIFY_USER:-admin}"
VERIFY_PASS="${QG_VERIFY_PASS:-Ab123456}"
# 项目属主：aomen 的 pm2 进程和 node_modules/.next 都属于它；root 运行时会 sudo -u 切换过去
APP_USER="${QG_APP_USER:-}"
# 跳过匹配该正则的 SQL 文件名（默认跳过 query_ 开头的只读校验脚本）
SQL_SKIP_PATTERN="${QG_SQL_SKIP_PATTERN-^query_}"
[ "${QG_SQL_INCLUDE_ALL:-0}" = 1 ] && SQL_SKIP_PATTERN=""
# 构建时保留 .next/cache（webpack 缓存），重试会快很多；默认关闭（与手册一致，每次全量）
KEEP_NEXT_CACHE="${QG_KEEP_NEXT_CACHE:-0}"
KEEP_NEXT_CACHE="$(printf '%s' "$KEEP_NEXT_CACHE" | tr '[:upper:]' '[:lower:]')"
case "$KEEP_NEXT_CACHE" in 1|true|yes|on) KEEP_NEXT_CACHE=1 ;; *) KEEP_NEXT_CACHE=0 ;; esac
# 构建前 swap 不足时自动追加（不再询问）
AUTO_SWAP="${QG_AUTO_SWAP:-1}"; AUTO_SWAP="$(printf '%s' "$AUTO_SWAP" | tr '[:upper:]' '[:lower:]')"
case "$AUTO_SWAP" in 1|true|yes|on) AUTO_SWAP=1 ;; *) AUTO_SWAP=0 ;; esac
# 构建因 OOM 失败时，自动加 swap 并重试一次
AUTO_RETRY="${QG_AUTO_RETRY:-1}"; AUTO_RETRY="$(printf '%s' "$AUTO_RETRY" | tr '[:upper:]' '[:lower:]')"
case "$AUTO_RETRY" in 1|true|yes|on) AUTO_RETRY=1 ;; *) AUTO_RETRY=0 ;; esac
# 构建期间暂停 MySQL（释放 ~500MB 内存；构建结束自动恢复，失败也会恢复）
STOP_MYSQL="${QG_STOP_MYSQL:-0}"; STOP_MYSQL="$(printf '%s' "$STOP_MYSQL" | tr '[:upper:]' '[:lower:]')"
case "$STOP_MYSQL" in 1|true|yes|on) STOP_MYSQL=1 ;; *) STOP_MYSQL=0 ;; esac
MYSQL_PAUSED=0

STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_TAG="$STAMP"   # 备份文件后缀；回滚前备份当前版本时换成 <STAMP>-before-rollback
LOG_DIR="$BACKUP_DIR/logs"
LOG="$LOG_DIR/upgrade-$STAMP.log"

AUTO=0        # 1 = 全自动（不询问，默认值当 Y）
ASSUME_YES=0  # 1 = 询问一律按 Y（数据库恢复除外）
ZIP_GIVEN=""
ACTION=""
SQL_EXECUTED=0
SQL_FILES=()
SQL_SKIPPED=()

STAGE_DIR=""
CRED_FILE=""
MYSQL_BIN=""
MYSQLDUMP_BIN=""
PM2_BIN=""

# ------------------------------ 输出函数 ------------------------------------
if [ -t 1 ]; then
  C_RED=$'\033[31m'; C_GRN=$'\033[32m'; C_YEL=$'\033[33m'
  C_CYA=$'\033[36m'; C_DIM=$'\033[2m'; C_RST=$'\033[0m'
else
  C_RED=""; C_GRN=""; C_YEL=""; C_CYA=""; C_DIM=""; C_RST=""
fi

logline() { printf '%s %s\n' "[$(date '+%F %T')]" "$*" >>"$LOG" 2>/dev/null || true; }
say()  { printf '%s\n' "$*"; logline "$*"; }
step() { printf '\n%s==== %s ====%s\n' "$C_CYA" "$*" "$C_RST"; logline "==== $* ===="; }
info() { printf '      %s\n' "$*"; logline "      $*"; }
ok()   { printf '%s      [OK] %s%s\n' "$C_GRN" "$*" "$C_RST"; logline "[OK] $*"; }
warn() { printf '%s      [提示] %s%s\n' "$C_YEL" "$*" "$C_RST"; logline "[提示] $*"; }
err()  { printf '%s[错误] %s%s\n' "$C_RED" "$*" "$C_RST"; logline "[错误] $*"; }
die()  { err "$*"; printf '\n  详细日志：%s\n' "$LOG"; cleanup; exit 1; }

cleanup() {
  # 构建中途异常退出时，确保 MySQL 被恢复（否则库会一直停着）
  if [ "${MYSQL_PAUSED:-0}" = 1 ] && declare -F mysql_resume_after_build >/dev/null 2>&1; then
    mysql_resume_after_build
  fi
  [ -n "$STAGE_DIR" ] && [ -d "$STAGE_DIR" ] && rm -rf "$STAGE_DIR"
  [ -n "$CRED_FILE" ] && [ -f "$CRED_FILE" ] && rm -f "$CRED_FILE"
}
trap cleanup EXIT INT TERM

confirm() { # confirm "问题" [Y|N]
  local q="$1" def="${2:-N}" ans=""
  if [ "$AUTO" = 1 ]; then [ "$def" = "Y" ]; return; fi
  if [ "$ASSUME_YES" = 1 ]; then return 0; fi
  if [ ! -t 0 ]; then [ "$def" = "Y" ]; return; fi
  printf '%s [%s/%s] ' "$q" "$([ "$def" = Y ] && echo Y || echo y)" "$([ "$def" = Y ] && echo n || echo N)"
  read -r ans || ans=""
  ans="${ans:-$def}"
  case "$ans" in [Yy]*) return 0 ;; *) return 1 ;; esac
}

usage() {
  cat <<EOF
用法: bash $(basename "$0") [选项]

  (无参数)      交互菜单
  --auto        完整升级：自动选最新 zip、自动确认
  --sql-only    只执行 SQL 文件
  --code-only   只升级代码包
  --zip <file>  指定 zip（可与 --code-only/--auto 组合）
  --status      查看状态
  --rollback    回滚（从 qgTest-backup 选源码包）
  --yes         所有询问默认 Y（数据库恢复仍需手动输入确认）
  -h, --help    显示帮助

环境变量覆盖：QG_BASE QG_PROJECT QG_BACKUP QG_SQL_DIR QG_PACK_DIR
              QG_PM2_NAME QG_PORT QG_HEAP MYSQL_CLI_USER MYSQL_CLI_PASSWORD
EOF
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --auto)      ACTION="full"; AUTO=1; ASSUME_YES=1 ;;
      --sql-only)  ACTION="sql" ;;
      --code-only) ACTION="code" ;;
      --zip)       shift; ZIP_GIVEN="${1:-}" ;;
      --status)    ACTION="status" ;;
      --rollback)  ACTION="rollback" ;;
      --yes)       ASSUME_YES=1 ;;
      -h|--help)   usage; exit 0 ;;
      *) die "未知参数：$1（用 --help 查看用法）" ;;
    esac
    shift
  done
}

# ------------------------------ 前置检查 ------------------------------------
init_env() {
  mkdir -p "$LOG_DIR" 2>/dev/null || die "无法创建日志目录 $LOG_DIR"
  : >"$LOG" 2>/dev/null || true
  mkdir -p "$SQL_DIR" "$SQL_DONE" "$PACK_DIR" "$BACKUP_DIR" 2>/dev/null || true

  # 单实例锁
  if command -v flock >/dev/null 2>&1; then
    exec 9>/var/lock/qgtest-upgrade.lock 2>/dev/null || exec 9>"$BACKUP_DIR/.upgrade.lock"
    if ! flock -n 9; then
      err "已有升级脚本在运行（锁被占用）"
      if command -v fuser >/dev/null 2>&1; then
        local holder
        holder="$(fuser /var/lock/qgtest-upgrade.lock 2>/dev/null | tr -d ' ')"
        if [ -n "$holder" ]; then
          info "持有进程 PID：$holder"
          ps -o pid,etime,cmd -p "$holder" 2>/dev/null | sed 's/^/      /'
          info "如果它只是停在菜单里没在操作，可以结束它：kill $holder"
        fi
      fi
      die "请等它结束后再运行"
    fi
  fi

  [ -f /etc/redhat-release ] && OS_FAMILY=rhel
  case "$(uname -s)" in
    Linux) : ;;
    *) die "本脚本只能在 Linux 服务器上运行（当前：$(uname -s)）" ;;
  esac
}

find_bin() { # find_bin 名称 候选路径...
  local name="$1"; shift
  local p
  p="$(command -v "$name" 2>/dev/null || true)"
  [ -n "$p" ] && { printf '%s' "$p"; return 0; }
  for p in "$@"; do [ -x "$p" ] && { printf '%s' "$p"; return 0; }; done
  return 1
}

detect_mysql() {
  MYSQL_BIN="$(find_bin mysql "$MYSQL_HOME/bin/mysql" /usr/local/mysql/bin/mysql /usr/bin/mysql)" \
    || die "找不到 mysql 客户端（可设置 QG_MYSQL_HOME）"
  MYSQLDUMP_BIN="$(find_bin mysqldump "$MYSQL_HOME/bin/mysqldump" /usr/local/mysql/bin/mysqldump /usr/bin/mysqldump)" \
    || die "找不到 mysqldump（数据库备份必需，可设置 QG_MYSQL_HOME）"
  info "mysql     : $MYSQL_BIN"
  info "mysqldump : $MYSQLDUMP_BIN"
}

detect_pm2() {
  PM2_BIN="$(find_bin pm2 /usr/local/bin/pm2 /usr/bin/pm2 \
      "$(npm bin -g 2>/dev/null || true)/pm2")" || PM2_BIN=""
  if [ -z "$PM2_BIN" ]; then
    for PM2_BIN in "$HOME"/.nvm/versions/node/*/bin/pm2 /usr/local/node*/bin/pm2; do
      [ -x "$PM2_BIN" ] || continue
      break
    done
    [ -x "${PM2_BIN:-}" ] || PM2_BIN=""
  fi
  [ -n "$PM2_BIN" ] && info "pm2       : $PM2_BIN"
}

detect_unzip() {
  command -v unzip >/dev/null 2>&1 && return 0
  warn "服务器没有 unzip"
  confirm "现在安装 unzip？" Y || die "缺少 unzip，无法解压代码包"
  if command -v yum >/dev/null 2>&1; then yum install -y unzip >/dev/null 2>&1
  elif command -v dnf >/dev/null 2>&1; then dnf install -y unzip >/dev/null 2>&1
  elif command -v apt-get >/dev/null 2>&1; then apt-get update -y >/dev/null 2>&1; apt-get install -y unzip >/dev/null 2>&1
  fi
  command -v unzip >/dev/null 2>&1 || die "unzip 安装失败，请手动安装"
  ok "unzip 已安装"
}

check_project() {
  [ -d "$PROJECT" ] || die "项目目录不存在：$PROJECT（可用 QG_PROJECT 覆盖）"
}

detect_app_user() {
  if [ -z "$APP_USER" ]; then
    APP_USER="$(stat -c %U "$PROJECT" 2>/dev/null || true)"
    [ -n "$APP_USER" ] || APP_USER="$(id -un)"
  fi
  ME="$(id -un)"
  # 日志目录若属主是 root，构建（以项目属主身份）写不进去，这里顺手修正
  if [ "$ME" = root ] && [ -n "$APP_USER" ]; then
    mkdir -p "$LOG_DIR" 2>/dev/null || true
    chown -R "$APP_USER":"$APP_USER" "$LOG_DIR" 2>/dev/null || true
  fi
  if [ "$APP_USER" != "$ME" ]; then
    info "项目属主 : $APP_USER（当前用户 $ME，pm2/npm/构建将用 sudo -u 切换）"
    if [ "$ME" != root ] && ! sudo -n -u "$APP_USER" true >/dev/null 2>&1; then
      die "当前用户 $ME 无法切换到 $APP_USER 执行（需要 root 或免密 sudo）"
    fi
  else
    info "项目属主 : $APP_USER（即当前用户）"
  fi
}

# 以项目属主身份执行命令；$1 是在项目目录下执行的命令字符串
run_in_project_as_app() {
  if [ "$APP_USER" = "${ME:-$(id -un)}" ]; then
    ( cd "$PROJECT" && bash -lc "$1" )
  else
    sudo -u "$APP_USER" -H bash -lc "cd '$PROJECT' && $1"
  fi
}

# 以项目属主身份执行 pm2 子命令（使用该用户的 ~/.pm2）
pm2_cmd() {
  if [ "$APP_USER" = "${ME:-$(id -un)}" ] || [ -z "${PM2_BIN:-}" ]; then
    "$PM2_BIN" "$@"
  else
    sudo -u "$APP_USER" -H "$PM2_BIN" "$@"
  fi
}

# ------------------------------ 数据库连接 ----------------------------------
env_value() { # env_value KEY
  local key="$1" f="$PROJECT/.env.local" v=""
  [ -f "$f" ] || return 1
  v="$(grep -E "^[[:space:]]*$key[[:space:]]*=" "$f" | tail -n 1 | cut -d= -f2-)"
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
    printf 'user="%s"\n'   "$(cnf_escape "$1")"
    printf 'password="%s"\n' "$(cnf_escape "$2")"
    printf 'host="%s"\n'   "$(cnf_escape "$3")"
    printf 'port="%s"\n'   "$(cnf_escape "$4")"
  } >"$CRED_FILE"
  CRED_ARGS=(--defaults-extra-file="$CRED_FILE")
}

db_ping() { "$MYSQL_BIN" "${CRED_ARGS[@]}" -e "SELECT 1" >/dev/null 2>&1; }

setup_db_conn() {
  local user="${MYSQL_CLI_USER:-}" pass="${MYSQL_CLI_PASSWORD:-}"
  DB_HOST="$(env_value DB_HOST || true)"; DB_HOST="${DB_HOST:-127.0.0.1}"
  DB_PORT="$(env_value DB_PORT || true)"; DB_PORT="${DB_PORT:-3306}"
  DB_NAME="$(env_value DB_NAME || true)"; DB_NAME="${DB_NAME:-lottery}"
  local env_user env_pass
  env_user="$(env_value DB_USER || true)"
  env_pass="$(env_value DB_PASSWORD || true)"

  if [ -z "$user" ]; then user="${env_user:-root}"; fi
  if [ -z "$pass" ]; then pass="$env_pass"; fi

  write_cred_file "$user" "$pass" "$DB_HOST" "$DB_PORT"
  if db_ping; then
    ok "数据库连接正常：${user}@${DB_HOST}:${DB_PORT}/${DB_NAME}"
    return 0
  fi

  warn ".env.local 里的数据库账号连不上（用户：$user）"
  if [ ! -t 0 ] || [ "$AUTO" = 1 ]; then
    die "数据库连接失败；可用 MYSQL_CLI_USER / MYSQL_CLI_PASSWORD 指定账号后重试"
  fi
  local try=0
  while [ $try -lt 3 ]; do
    try=$((try + 1))
    printf '  请输入 MySQL 用户名（回车放弃）：'
    read -r user || user=""
    [ -z "$user" ] && die "未提供数据库账号，终止"
    printf '  请输入 %s 的密码（不回显）：' "$user"
    read -r -s pass || pass=""
    printf '\n'
    write_cred_file "$user" "$pass" "$DB_HOST" "$DB_PORT"
    db_ping && { ok "数据库连接正常：${user}@${DB_HOST}:${DB_PORT}/${DB_NAME}"; return 0; }
    warn "连接失败，已重试 $try 次"
  done
  die "数据库连接失败，终止"
}

# ------------------------------ 备份 ----------------------------------------
backup_env_and_src() {
  local envf="$PROJECT/.env.local" out
  mkdir -p "$BACKUP_DIR"
  if [ -f "$envf" ]; then
    out="$BACKUP_DIR/aomen.env.local.$BACKUP_TAG.bak"
    cp -f "$envf" "$out" || die "备份 .env.local 失败"
    chmod 600 "$out"
    ok "已备份 .env.local -> $out"
  else
    warn "项目没有 .env.local，跳过环境文件备份"
  fi

  out="$BACKUP_DIR/aomen-src-$BACKUP_TAG.tar.gz"
  info "备份源码（含 .next，不含 node_modules）..."
  tar --exclude=node_modules -czf "$out" -C "$(dirname "$PROJECT")" "$(basename "$PROJECT")" \
    || die "源码备份失败，终止升级"
  ok "已备份源码 -> $out（$(du -h "$out" | cut -f1)）"
}

backup_db() {
  local out="$BACKUP_DIR/lottery-$STAMP.sql"
  info "备份数据库 $DB_NAME（mysqldump 中，请稍候）..."
  "$MYSQLDUMP_BIN" "${CRED_ARGS[@]}" --default-character-set=utf8mb4 \
      --single-transaction --quick --routines --triggers "$DB_NAME" >"$out" 2>"$LOG_DIR/dump-error-$STAMP.log"
  local rc=$?
  if [ $rc -ne 0 ]; then
    tail -n 20 "$LOG_DIR/dump-error-$STAMP.log" 2>/dev/null
    rm -f "$out"
    die "数据库备份失败（exit $rc），终止升级"
  fi
  [ -s "$out" ] || { rm -f "$out"; die "数据库备份文件为空，终止升级"; }
  ok "已备份数据库 -> $out（$(du -h "$out" | cut -f1)）"
}

# ------------------------------ SQL 执行 ------------------------------------
collect_sql_files() {
  SQL_FILES=()
  SQL_SKIPPED=()
  local f base
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    base="$(basename "$f")"
    if [ -n "$SQL_SKIP_PATTERN" ] && printf '%s' "$base" | grep -Eq "$SQL_SKIP_PATTERN"; then
      SQL_SKIPPED+=("$f")
      continue
    fi
    SQL_FILES+=("$f")
  done < <(find "$SQL_DIR" -mindepth 1 -maxdepth 1 -type f -name '*.sql' -printf '%p\n' 2>/dev/null | sort -V)
}

has_utf8_bom() { [ "$(head -c 3 "$1" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = "efbbbf" ]; }

run_one_sql() { # run_one_sql 文件
  local f="$1" base src perr rc out moved
  base="$(basename "$f")"
  src="$f"
  perr="$(mktemp "${TMPDIR:-/tmp}/qgtest-sql.XXXXXX")"

  if has_utf8_bom "$f"; then
    src="$(mktemp "${TMPDIR:-/tmp}/qgtest-sql-nobom.XXXXXX")"
    tail -c +4 "$f" >"$src"
    warn "$base 带 UTF-8 BOM，已自动去掉后执行"
  fi

  info "执行 $base ..."
  local t0; t0=$(date +%s)
  "$MYSQL_BIN" "${CRED_ARGS[@]}" --default-character-set=utf8mb4 "$DB_NAME" <"$src" >"$perr" 2>&1
  rc=$?
  local cost=$(( $(date +%s) - t0 ))

  [ "$src" != "$f" ] && rm -f "$src"

  if [ $rc -ne 0 ]; then
    err "$base 执行失败（exit $rc，耗时 ${cost}s），文件保留在 $SQL_DIR"
    printf '%s\n' "----- $base 输出（最后 40 行）-----"
    tail -n 40 "$perr"
    printf '%s\n' "----------------------------------"
    logline "SQL 失败：$base"
    rm -f "$perr"
    return $rc
  fi

  [ -s "$perr" ] && { say "  --- $base 输出 ---"; sed 's/^/  /' "$perr"; }
  rm -f "$perr"

  moved="$SQL_DONE/$(date +%Y%m%d-%H%M%S)-$base"
  [ -e "$moved" ] && moved="${moved%.sql}-$$.sql"
  mv -f "$f" "$moved" || { err "移到 executed 失败：$moved"; return 1; }
  printf '%s\t%s\tOK\t%s\n' "$(date '+%F %T')" "$base" "$cost" >>"$SQL_DONE/executed.log"
  ok "$base 执行成功（${cost}s），已移动到 executed/"
  return 0
}

sql_verify() {
  info "数据库验证："
  "$MYSQL_BIN" "${CRED_ARGS[@]}" "$DB_NAME" -e "SHOW TABLES LIKE 'conf_user_%';" 2>&1 | sed 's/^/      /' || true
  "$MYSQL_BIN" "${CRED_ARGS[@]}" "$DB_NAME" -e "SELECT COUNT(*) AS menus FROM conf_menu;" 2>&1 | sed 's/^/      /' || true
  "$MYSQL_BIN" "${CRED_ARGS[@]}" "$DB_NAME" -e "SELECT username,role,status FROM conf_user_account;" 2>&1 | sed 's/^/      /' || true
}

do_sql() {
  step "执行 SQL（$SQL_DIR）"
  collect_sql_files
  if [ ${#SQL_SKIPPED[@]} -gt 0 ]; then
    warn "跳过 ${#SQL_SKIPPED[@]} 个文件（匹配 $SQL_SKIP_PATTERN，视为只读校验脚本，不执行也不移动）："
    local sf
    for sf in "${SQL_SKIPPED[@]}"; do printf '            - %s\n' "$(basename "$sf")"; done
    info "确实要执行它们：QG_SQL_INCLUDE_ALL=1 bash $0 --sql-only"
  fi
  if [ ${#SQL_FILES[@]} -eq 0 ]; then
    info "没有待执行的 .sql 文件"
    return 0
  fi

  say "待执行 ${#SQL_FILES[@]} 个文件（按文件名排序）："
  local i f
  for i in "${!SQL_FILES[@]}"; do
    f="${SQL_FILES[$i]}"
    printf '  %2d) %-55s %6s  %s\n' $((i + 1)) "$(basename "$f")" "$(du -h "$f" | cut -f1)" \
      "$(date -r "$f" '+%F %H:%M' 2>/dev/null)"
  done
  say "  执行成功的会移动到 $SQL_DONE/，失败的留在原地。"

  confirm "确认执行以上 SQL？" Y || { warn "已取消 SQL 执行"; return 2; }

  for f in "${SQL_FILES[@]}"; do
    if ! run_one_sql "$f"; then
      err "已停止。请修正该文件后重新运行脚本（已成功的文件不会重复执行）。"
      return 1
    fi
    SQL_EXECUTED=$((SQL_EXECUTED + 1))
  done

  ok "SQL 全部执行成功（${SQL_EXECUTED} 个）"
  sql_verify
  return 0
}

# ------------------------------ 选择代码包 ----------------------------------
choose_zip() {
  local zips=() line
  while IFS= read -r line; do
    [ -n "$line" ] && zips+=("$line")
  done < <(find "$PACK_DIR" -mindepth 1 -maxdepth 1 -type f -name '*.zip' -printf '%T@\t%p\n' 2>/dev/null \
             | sort -rn | cut -f2-)

  if [ ${#zips[@]} -eq 0 ]; then
    die "目录里没有 zip 包：$PACK_DIR"
  fi

  if [ -n "$ZIP_GIVEN" ]; then
    [ -f "$ZIP_GIVEN" ] || die "指定的 zip 不存在：$ZIP_GIVEN"
    ZIP="$ZIP_GIVEN"
    ok "使用指定代码包：$ZIP"
    return 0
  fi

  if [ "$AUTO" = 1 ] || [ "$ASSUME_YES" = 1 ] || [ ! -t 0 ] || [ ${#zips[@]} -eq 1 ]; then
    ZIP="${zips[0]}"
    ok "使用最新代码包：$(basename "$ZIP")"
    return 0
  fi

  say "可用的代码包（按时间倒序）："
  local i
  for i in "${!zips[@]}"; do
    printf '  %2d) %-50s %8s  %s\n' $((i + 1)) "$(basename "${zips[$i]}")" \
      "$(du -h "${zips[$i]}" | cut -f1)" "$(date -r "${zips[$i]}" '+%F %H:%M' 2>/dev/null)"
  done
  printf '  选择要升级的包 [1]: '
  local sel=""; read -r sel || sel=""
  sel="${sel:-1}"
  case "$sel" in
    ''|*[!0-9]*) die "输入无效：$sel" ;;
  esac
  [ "$sel" -ge 1 ] && [ "$sel" -le ${#zips[@]} ] || die "序号超出范围：$sel"
  ZIP="${zips[$((sel - 1))]}"
  ok "已选择：$(basename "$ZIP")"
}

# 升级成功后把用过的 zip 归档到 PACK_DONE（默认 qgTest-upgradePacks/execute_release/）
archive_zip() {
  [ -n "${ZIP:-}" ] && [ -f "$ZIP" ] || return 0
  if [ "$(dirname "$ZIP")" != "$PACK_DIR" ]; then
    info "代码包不在 $PACK_DIR 下，不归档：$ZIP"
    return 0
  fi
  mkdir -p "$PACK_DONE" 2>/dev/null || { warn "无法创建归档目录 $PACK_DONE，代码包未移动"; return 0; }
  local base target
  base="$(basename "$ZIP")"
  target="$PACK_DONE/$(date +%Y%m%d-%H%M%S)-$base"
  [ -e "$target" ] && target="${target%.zip}-$$.zip"
  if mv -f "$ZIP" "$target" 2>/dev/null; then
    ok "代码包已归档：$target"
  else
    warn "代码包移动失败，仍留在 $PACK_DIR：$base"
  fi
}

validate_zip() {
  command -v unzip >/dev/null 2>&1 || die "缺少 unzip"
  unzip -l "$ZIP" >/dev/null 2>&1 || die "zip 损坏或无法读取：$ZIP"
  if unzip -l "$ZIP" | grep -q '\.env\.local'; then
    warn "zip 里包含 .env.local —— 已配置为忽略，不会覆盖服务器配置"
  fi
}

stage_zip() {
  STAGE_DIR="$(mktemp -d "$APP_BASE/.upgrade-stage.XXXXXX")" || die "无法创建临时目录"
  info "解压到临时目录并校验..."
  unzip -q -o "$ZIP" -d "$STAGE_DIR" || die "解压失败：$ZIP"

  # zip 若是"顶层一个文件夹"的形式，自动把内容提上来
  if [ ! -d "$STAGE_DIR/app" ]; then
    local top
    top="$(find "$STAGE_DIR" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
    if [ -n "$top" ] && [ -d "$top/app" ]; then
      info "检测到顶层目录 $(basename "$top")，自动剥离"
      find "$top" -mindepth 1 -maxdepth 1 -exec mv -t "$STAGE_DIR" {} +
      rmdir "$top" 2>/dev/null || true
    fi
  fi

  [ -d "$STAGE_DIR/app" ]        || die "代码包缺少 app/ 目录"
  [ -d "$STAGE_DIR/components" ] || die "代码包缺少 components/ 目录"
  [ -d "$STAGE_DIR/lib" ]        || die "代码包缺少 lib/ 目录"
  [ -f "$STAGE_DIR/package.json" ] || die "代码包缺少 package.json"
  rm -f "$STAGE_DIR/.env.local"
  ok "代码包结构校验通过"
}

# ------------------------------ 替换 / 依赖 / 构建 --------------------------
md5_of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }

pm2_running() { [ -n "${PM2_BIN:-}" ] && pm2_cmd describe "$PM2_NAME" >/dev/null 2>&1; }

stop_app() {
  if [ -z "${PM2_BIN:-}" ]; then
    warn "找不到 pm2，跳过停止服务"
    return 0
  fi
  if pm2_running; then
    step "停止服务（pm2 stop $PM2_NAME，用户 ${APP_USER:-$(id -un)}）"
    pm2_cmd stop "$PM2_NAME" || die "pm2 stop 失败"
    ok "服务已停止"
  else
    info "pm2 中没有 $PM2_NAME 进程（可能尚未启动过），跳过 stop"
  fi
}

replace_source() {
  step "替换源码"
  local old_pkg old_lock
  old_pkg="$(md5_of "$PROJECT/package.json")"
  old_lock="$(md5_of "$PROJECT/package-lock.json")"

  # 用项目属主身份替换，保证新文件属主正确（root 直接 cp -a 会留成 root 属主）
  chmod -R a+rX "$STAGE_DIR" 2>/dev/null || true
  run_in_project_as_app "rm -rf app components lib .next && cp -a '$STAGE_DIR/.' ." \
    || die "替换源码失败"

  NEW_PKG="$(md5_of "$PROJECT/package.json")"
  NEW_LOCK="$(md5_of "$PROJECT/package-lock.json")"
  if [ "$old_pkg" != "$NEW_PKG" ] || [ "$old_lock" != "$NEW_LOCK" ]; then
    DEPS_CHANGED=1
    warn "package.json / package-lock.json 有变化，需要 npm ci"
  else
    DEPS_CHANGED=0
    info "依赖锁文件未变化，可跳过 npm ci"
  fi
  [ -f "$PROJECT/.env.local" ] || warn "项目没有 .env.local，服务可能无法连接数据库"
  ok "源码已替换（.env.local 与 node_modules 保留）"
  if [ -f "$PROJECT/package-lock.json" ] && grep -q 'npm\.nie\.netease\.com' "$PROJECT/package-lock.json"; then
    warn "package-lock.json 里仍有网易内网 npm 源，npm ci 可能卡住"
  fi
}

install_deps() {
  local force="${1:-0}"
  if [ "$force" != 1 ] && [ "${DEPS_CHANGED:-1}" != 1 ] && [ -d "$PROJECT/node_modules" ]; then
    info "跳过 npm ci"
    return 0
  fi
  step "安装依赖 npm ci（用户 ${APP_USER:-$(id -un)}）"
  run_in_project_as_app \
    "npm config set registry https://registry.npmmirror.com >/dev/null 2>&1; npm ci --no-audit --no-fund" \
    2>&1 | tee -a "$LOG"
  local rc=${PIPESTATUS[0]}
  [ $rc -eq 0 ] || die "npm ci 失败（exit $rc），终止（未启动新版本）"
  ok "依赖安装完成"
}

ensure_swap() {
  local swaptotal memtotal
  swaptotal="$(awk '/^SwapTotal:/{print $2}' /proc/meminfo 2>/dev/null || echo 0)"
  if [ "${swaptotal:-0}" -gt 0 ]; then
    local swapmb=""
    command -v free >/dev/null 2>&1 && swapmb="$(free -m | awk '/^Swap:/{print $2" MB "}')"
    info "swap 已启用：${swapmb}$(swapon --show --noheadings 2>/dev/null | wc -l) 个设备"
    memtotal="$(awk '/^MemTotal:/{print int($2/1024)}' /proc/meminfo 2>/dev/null || echo 0)"
    local need=2048
    [ "${memtotal:-0}" -lt 2048 ] && need=4000
    if [ $(( ${swaptotal:-0}/1024 )) -lt "$need" ]; then
      warn "内存 ${memtotal}MB + swap $(( ${swaptotal:-0}/1024 ))MB 偏小（建议 swap ≥ ${need}MB），WASM 全量构建容易被 OOM 杀掉"
      if [ "$AUTO_SWAP" = 1 ]; then
        info "autoSwap=true，自动追加 swap"
        create_extra_swap
      elif [ "$AUTO" != 1 ] && [ -t 0 ] && confirm "要不要再加 $SWAP_SIZE swap（/swapfile2）？" Y; then
        create_extra_swap
      fi
    fi
    return 0
  fi
  warn "当前没有启用 swap，WASM 构建容易被 OOM 杀掉"
  if [ "$AUTO_SWAP" != 1 ] && [ "$AUTO" != 1 ]; then
    confirm "现在创建 $SWAP_SIZE swap 文件？" Y || die "未启用 swap，已取消构建"
  fi
  [ "$(id -u)" = 0 ] || die "创建 swap 需要 root 权限"
  if [ -e /swapfile ]; then
    warn "/swapfile 已存在但未启用，尝试 swapon"
    swapon /swapfile || die "swapon /swapfile 失败"
  else
    fallocate -l "$SWAP_SIZE" /swapfile 2>/dev/null || dd if=/dev/zero of=/swapfile bs=1M count=2048 status=none
    chmod 600 /swapfile
    mkswap /swapfile >/dev/null || die "mkswap 失败"
    swapon /swapfile || die "swapon 失败"
  fi
  grep -q '^/swapfile[[:space:]]' /etc/fstab 2>/dev/null || echo '/swapfile none swap sw 0 0' >>/etc/fstab
  ok "swap 已启用：$(swapon --show --noheadings 2>/dev/null | head -n 1)"
}

create_extra_swap() {
  local f=/swapfile2
  [ "$(id -u)" = 0 ] || { warn "不是 root，跳过创建 swap"; return 0; }
  if swapon --show --noheadings 2>/dev/null | grep -q "$f"; then
    info "$f 已在使用，跳过"
    return 0
  fi
  if [ -e "$f" ]; then
    warn "$f 已存在，尝试 swapon"
    swapon "$f" 2>/dev/null && { ok "已启用 $f"; return 0; }
    return 0
  fi
  info "创建 $SWAP_SIZE 的 $f ..."
  fallocate -l "$SWAP_SIZE" "$f" 2>/dev/null || dd if=/dev/zero of="$f" bs=1M count=2048 status=none
  chmod 600 "$f"
  mkswap "$f" >/dev/null 2>&1 || { warn "mkswap 失败"; return 0; }
  swapon "$f" || { warn "swapon $f 失败"; return 0; }
  grep -q "^$f[[:space:]]" /etc/fstab 2>/dev/null || echo "$f none swap sw 0 0" >>/etc/fstab
  ok "已加 $SWAP_SIZE swap：$(swapon --show --noheadings 2>/dev/null | tail -n 1)"
}

mysql_is_running() { pgrep -x mysqld >/dev/null 2>&1; }

# 构建前暂停 MySQL：这台 2C2G 机器上 mysqld 常驻约 500MB，是构建 OOM 的主要来源
mysql_pause_for_build() {
  [ "$STOP_MYSQL" = 1 ] || return 0
  mysql_is_running || return 0
  info "构建期间暂停 MySQL 释放内存（构建结束自动恢复）"
  MYSQL_PAUSED=1
  pkill -TERM -x mysqld 2>/dev/null || true
  local i=0
  while mysql_is_running && [ $i -lt 60 ]; do sleep 1; i=$((i+1)); done
  mysql_is_running && warn "MySQL 未在 60 秒内停止，继续构建（内存可能仍紧张）"
  return 0
}

mysql_resume_after_build() {
  [ "${MYSQL_PAUSED:-0}" = 1 ] || return 0
  MYSQL_PAUSED=0
  info "恢复 MySQL ..."
  local starter="$APP_BASE/start-mysql.sh"
  if [ -x "$starter" ]; then
    if [ "${APP_USER:-}" = "$(id -un)" ]; then bash "$starter" || true
    else sudo -u "$APP_USER" -H bash "$starter" || true; fi
  else
    local start_cmd="cd '$MYSQL_HOME' && nohup ./bin/mysqld_safe --user=mysql --datadir='$MYSQL_HOME/data' --socket='$MYSQL_HOME/mysql.sock' >/tmp/mysqld_safe.out 2>&1 &"
    if [ "${APP_USER:-}" = "$(id -un)" ]; then bash -lc "$start_cmd" || true
    else sudo -u "$APP_USER" -H bash -lc "$start_cmd" || true; fi
  fi
  local i=0
  while ! mysql_is_running && [ $i -lt 60 ]; do sleep 2; i=$((i+2)); done
  if mysql_is_running; then ok "MySQL 已恢复"; else warn "MySQL 恢复失败，请手动执行 $starter"; fi
}

build_once() { # $1=日志文件 $2=清理命令；nohup 后台构建 + 轮询，SSH 断开也不影响
  local blog="$1" clean="$2" pidf="/tmp/qgtest-build-$$.pid"
  local tlog="/tmp/qgtest-build-$STAMP.log"   # 构建以 admin 身份跑，先写 /tmp（备份目录可能 root 属主）
  local i=0 pid="" sz=""

  # 有残留构建先等它结束，避免两个构建互抢内存（最多 15 分钟）
  if pgrep -f "next build --webpack" >/dev/null 2>&1; then
    warn "检测到已有 next build 在运行，先等它结束（最多 15 分钟）"
    i=0
    while pgrep -f "next build --webpack" >/dev/null 2>&1 && [ $i -lt 900 ]; do sleep 5; i=$((i+5)); done
  fi

  rm -f "$pidf" "$tlog"
  run_in_project_as_app \
    "$clean && NEXT_TELEMETRY_DISABLED=1 NODE_OPTIONS='--max-old-space-size=$HEAP_MB' nohup ./node_modules/.bin/next build --webpack > '$tlog' 2>&1 & echo \$! > '$pidf'" \
    >/dev/null 2>&1 || true

  i=0
  while [ $i -lt 15 ] && [ ! -s "$pidf" ]; do sleep 1; i=$((i+1)); done
  [ -s "$pidf" ] && pid="$(tr -d ' \r\n' < "$pidf")"
  rm -f "$pidf"

  if [ -z "$pid" ]; then
    warn "拿不到构建进程号，改为等待 .next/BUILD_ID（最多 40 分钟）"
    i=0
    while [ ! -s "$PROJECT/.next/BUILD_ID" ] && [ $i -lt 2400 ]; do sleep 10; i=$((i+10)); done
    cp -f "$tlog" "$blog" 2>/dev/null || true
    return 0
  fi

  info "构建已在后台启动（PID $pid），日志：$tlog；SSH 断开不会中断构建"
  i=0
  while kill -0 "$pid" 2>/dev/null; do
    sleep 5; i=$((i+5))
    if [ $((i % 60)) -eq 0 ]; then
      sz="$(du -sh "$PROJECT/.next" 2>/dev/null | cut -f1)"
      info "构建中 ${i}s，.next ${sz:-?}"
    fi
    if [ $i -ge 3600 ]; then
      err "构建超过 60 分钟仍未结束，停止它"
      kill -TERM "$pid" 2>/dev/null || true
      break
    fi
  done
  cp -f "$tlog" "$blog" 2>/dev/null || true
  return 0
}

build_app() {
  step "构建（next build --webpack，用户 ${APP_USER:-$(id -un)}）"
  ensure_swap
  local blog="$LOG_DIR/build-$STAMP.log"
  local clean='rm -rf .next'
  if [ "$KEEP_NEXT_CACHE" = 1 ]; then
    if [ -s "$PROJECT/.next/BUILD_ID" ]; then
      clean='if [ -d .next/cache ]; then find .next -mindepth 1 -maxdepth 1 ! -name cache -exec rm -rf {} +; else rm -rf .next; fi'
      info "上次构建成功，保留 .next/cache（webpack 缓存）"
    else
      info "上次构建没有成功产物，本次强制全量构建（不保留缓存）"
    fi
  fi

  mysql_pause_for_build
  build_once "$blog" "$clean"

  if [ -s "$PROJECT/.next/BUILD_ID" ]; then
    ok "构建成功"
    mysql_resume_after_build
    return 0
  fi

  err "构建失败，日志：$blog"
  local oom=0
  grep -qE 'Killed|SIGKILL' "$blog" && oom=1
  if command -v dmesg >/dev/null 2>&1; then
    dmesg -T 2>/dev/null | tail -n 120 | grep -qiE 'out of memory|killed process' && oom=1
  fi
  local swaptotal
  swaptotal="$(awk '/^SwapTotal:/{print $2}' /proc/meminfo 2>/dev/null || echo 0)"

  if [ "$oom" = 1 ] && [ "$AUTO_RETRY" = 1 ] && [ $(( ${swaptotal:-0}/1024 )) -lt 4096 ]; then
    warn "检测到 OOM，自动追加 swap 后重试一次构建（上一轮日志另存为 $blog.failed）"
    cp -f "$blog" "$blog.failed" 2>/dev/null || true
    create_extra_swap
    if build_once "$blog" 'rm -rf .next' && [ -s "$PROJECT/.next/BUILD_ID" ]; then
      ok "重试构建成功"
      mysql_resume_after_build
      return 0
    fi
    err "重试后仍然失败，日志：$blog"
  fi

  mysql_resume_after_build

  if [ "$oom" = 1 ]; then
    if command -v dmesg >/dev/null 2>&1; then
      local oomlog
      oomlog="$(dmesg -T 2>/dev/null | tail -n 120 | grep -iE 'out of memory|killed process' | tail -3)"
      if [ -n "$oomlog" ]; then
        err "系统 OOM 记录："
        printf '%s\n' "$oomlog" | sed 's/^/      /'
      fi
    fi
  fi
  command -v free >/dev/null 2>&1 && info "当前内存：$(free -m | awk '/^Mem:/{printf "mem %s/%s MB ",$3,$2} /^Swap:/{printf "swap %s/%s MB",$3,$2}')"
  info "处理建议：把实例内存升到 4G，或换 glibc ≥ 2.29 的系统（可用原生 SWC）；"
  info "          也可以调大 runtime.swapSize 后重试。"
  return 1
}

start_app() {
  step "启动服务"
  if [ -z "${PM2_BIN:-}" ]; then
    err "找不到 pm2，请手动启动：cd $PROJECT && npm start"
    return 1
  fi
  if pm2_running; then
    pm2_cmd restart "$PM2_NAME" || die "pm2 restart 失败"
  else
    run_in_project_as_app "'$PM2_BIN' start npm --name '$PM2_NAME' -- start" || die "pm2 start 失败"
  fi
  pm2_cmd save >/dev/null 2>&1 || true
  ok "已启动 pm2 进程 $PM2_NAME（用户 ${APP_USER:-$(id -un)}）"
}

verify_app() {
  step "验证"
  local i code=""
  for i in $(seq 1 10); do
    code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 "http://127.0.0.1:$APP_PORT/" 2>/dev/null || true)"
    [ "$code" != "000" ] && [ -n "$code" ] && break
    sleep 2
  done
  if [ -z "$code" ] || [ "$code" = "000" ]; then
    err "端口 $APP_PORT 无响应，请查看：pm2 logs $PM2_NAME --lines 50 --nostream"
    return 1
  fi
  ok "首页响应 HTTP $code"

  local cookie rlog
  cookie="$(mktemp "${TMPDIR:-/tmp}/qgtest-cookie.XXXXXX")"
  rlog="$(mktemp "${TMPDIR:-/tmp}/qgtest-login.XXXXXX")"
  curl -s -c "$cookie" --max-time 8 -X POST "http://127.0.0.1:$APP_PORT/api/auth/login" \
    -H 'Content-Type: application/json' \
    -d "{\"username\":\"$VERIFY_USER\",\"password\":\"$VERIFY_PASS\"}" >"$rlog" 2>/dev/null || true
  local login_body; login_body="$(head -c 300 "$rlog" 2>/dev/null)"
  if printf '%s' "$login_body" | grep -q '"ok"'; then
    ok "登录接口正常（$VERIFY_USER）"
    if grep -qi 'secure' "$cookie" 2>/dev/null; then
      warn "登录 Cookie 带 Secure 标记，HTTP 部署下可能登录后跳回登录页（见部署手册「问题 5」）"
    fi
    local draws
    draws="$(curl -s -b "$cookie" --max-time 8 "http://127.0.0.1:$APP_PORT/api/draws/latest" | head -c 200)"
    if printf '%s' "$draws" | grep -q 'NO_SESSION'; then
      warn "受保护接口返回 NO_SESSION（登录未带 Cookie）"
    else
      info "受保护接口返回：${draws}"
    fi
  else
    warn "登录验证未通过（可能已改过密码）：${login_body:-无响应}"
    info "可设置 QG_VERIFY_USER / QG_VERIFY_PASS 后重试，或在浏览器确认"
  fi
  rm -f "$cookie" "$rlog"

  [ -n "${PM2_BIN:-}" ] && { pm2_cmd status "$PM2_NAME" 2>/dev/null | sed 's/^/  /' || true; }
  return 0
}

# ------------------------------ 回滚 ----------------------------------------
list_backup_tars() {
  find "$BACKUP_DIR" -mindepth 1 -maxdepth 1 -type f -name 'aomen-src-*.tar.gz' -printf '%T@\t%p\n' 2>/dev/null | sort -rn
}

restore_source_archive() { # restore_source_archive tar [envbak] [badsuffix]
  local tar="$1" envbak="${2:-}" badsuffix="${3:-bad}"
  local bad="$PROJECT.$badsuffix-$STAMP"
  stop_app || true
  [ -e "$bad" ] && bad="$bad-2"
  mv "$PROJECT" "$bad" || die "无法移动当前项目目录（$bad 可能已存在）"
  mkdir -p "$PROJECT"
  tar -xzf "$tar" -C "$PROJECT" --strip-components=1 \
    || die "解压源码备份失败，当前版本仍在 $bad"
  if [ -n "$envbak" ] && [ -f "$envbak" ]; then
    cp -f "$envbak" "$PROJECT/.env.local"
    chmod 600 "$PROJECT/.env.local"
  elif [ -f "$bad/.env.local" ]; then
    cp -f "$bad/.env.local" "$PROJECT/.env.local"
    chmod 600 "$PROJECT/.env.local"
    warn "没有对应的 .env.local 备份，已沿用原配置"
  fi
  [ -n "${APP_USER:-}" ] && chown -R "$APP_USER":"$APP_USER" "$PROJECT" 2>/dev/null || true
  ok "源码已恢复（被替换的版本保留在 $bad）"
}

do_rollback() { # do_rollback [silent]  silent=1 时不询问，直接用最新的备份
  local silent="${1:-0}"
  step "回滚代码"
  check_project
  local list=() line
  while IFS= read -r line; do
    [ -n "$line" ] && list+=("$line")
  done < <(list_backup_tars | cut -f2-)

  if [ ${#list[@]} -eq 0 ]; then
    die "没有找到源码备份：$BACKUP_DIR/aomen-src-*.tar.gz"
  fi

  local sel=1 i
  if [ "$silent" != 1 ] && [ "$AUTO" != 1 ] && [ -t 0 ] && [ ${#list[@]} -gt 1 ]; then
    say "可用的源码备份（按时间倒序）："
    for i in "${!list[@]}"; do
      printf '  %2d) %s  %s\n' $((i + 1)) "$(basename "${list[$i]}")" "$(du -h "${list[$i]}" | cut -f1)"
    done
    printf '  选择要回滚到的备份 [1]: '
    read -r sel || sel=""
    sel="${sel:-1}"
    case "$sel" in ''|*[!0-9]*) die "输入无效" ;; esac
    [ "$sel" -ge 1 ] && [ "$sel" -le ${#list[@]} ] || die "序号超出范围"
  fi
  local tar="${list[$((sel - 1))]}"
  local bstamp; bstamp="$(basename "$tar")"
  bstamp="${bstamp#aomen-src-}"; bstamp="${bstamp%.tar.gz}"
  local envbak="$BACKUP_DIR/aomen.env.local.$bstamp.bak"

  say "将回滚到：$(basename "$tar")"
  [ -f "$envbak" ] && info "对应环境备份：$(basename "$envbak")" || warn "没有对应的 .env.local 备份，将沿用当前配置"

  if [ "$silent" != 1 ]; then
    confirm "确认回滚（会停服务并替换源码）？" N || die "已取消回滚"
  fi

  BACKUP_TAG="${STAMP}-before-rollback"
  backup_env_and_src   # 回滚前也备份当前版本，防止回滚后又想回来
  restore_source_archive "$tar" "$envbak" bad

  DEPS_CHANGED=1
  install_deps 1
  if [ ! -s "$PROJECT/.next/BUILD_ID" ]; then
    warn "备份里没有 .next 构建产物，需要重新构建"
    build_app || die "回滚后构建失败，请人工处理；被替换的版本目录见上方输出"
  fi
  start_app
  verify_app || warn "回滚后验证未通过，请检查 pm2 日志"

  if [ "$SQL_EXECUTED" -gt 0 ]; then
    warn "本次升级执行过 $SQL_EXECUTED 个 SQL。若旧代码不兼容新表，需要恢复数据库备份："
    info "mysql -uroot -p lottery < $BACKUP_DIR/lottery-<时间>.sql"
    info "（恢复会覆盖升级后的新数据，默认不自动执行）"
  fi
  ok "回滚完成"
}

# ------------------------------ 流程 ----------------------------------------
flow_code_upgrade() {
  check_project
  detect_unzip
  choose_zip
  validate_zip

  say ""
  say "  项目目录 : $PROJECT"
  say "  代码包   : $ZIP（$(du -h "$ZIP" | cut -f1)）"
  say "  备份目录 : $BACKUP_DIR"
  confirm "开始升级代码？" Y || { warn "已取消"; return 2; }

  backup_env_and_src
  stage_zip
  stop_app
  replace_source

  local rc=0
  install_deps || rc=1
  if [ $rc -eq 0 ]; then
    build_app || rc=1
  fi
  if [ $rc -eq 0 ]; then
    start_app || rc=1
  fi
  if [ $rc -eq 0 ]; then
    verify_app || warn "服务已启动但验证有告警，请人工确认"
  fi

  if [ $rc -ne 0 ]; then
    err "升级未完成，新版本没有启动。"
    if [ -f "$BACKUP_DIR/aomen-src-$STAMP.tar.gz" ] && confirm "是否立即回滚到升级前版本？" Y; then
      restore_source_archive "$BACKUP_DIR/aomen-src-$STAMP.tar.gz" \
                             "$BACKUP_DIR/aomen.env.local.$STAMP.bak" failed
      DEPS_CHANGED=1
      install_deps 1 || true
      [ -s "$PROJECT/.next/BUILD_ID" ] || build_app || true
      start_app || true
      verify_app || true
      warn "已回滚到升级前版本"
    else
      warn "未回滚；升级前源码备份：$BACKUP_DIR/aomen-src-$STAMP.tar.gz"
    fi
    return 1
  fi
  ok "代码升级完成：$(basename "$ZIP")"
  archive_zip
  info "浏览器请 Ctrl+F5 强刷，检查菜单与权限配置。"
  return 0
}

flow_full() {
  local rc=0
  detect_unzip
  choose_zip
  validate_zip

  say ""
  say "  数据库   : ${DB_NAME}（${DB_USER:-?}@${DB_HOST:-127.0.0.1}:${DB_PORT:-3306}）"
  say "  项目目录 : $PROJECT"
  say "  代码包   : $ZIP（$(du -h "$ZIP" | cut -f1)）"
  say "  备份目录 : $BACKUP_DIR"
  confirm "开始完整升级（备份 -> 停服务 -> SQL -> 换代码 -> 构建 -> 启动）？" Y \
    || { warn "已取消"; return 2; }

  step "升级前备份"
  backup_db
  backup_env_and_src
  stage_zip

  stop_app
  do_sql; rc=$?
  if [ $rc -ne 0 ]; then
    if [ $rc -eq 1 ]; then
      err "SQL 执行失败，已停止后续步骤（未替换代码）。"
    else
      warn "已取消 SQL 执行，未替换代码。"
    fi
    warn "重新启动旧版本服务..."
    start_app || warn "旧版本服务重启失败，请手动执行：pm2 start $PM2_NAME"
    info "修复 SQL 后重新运行脚本即可（已成功的文件已移动到 executed/）。"
    return 1
  fi

  replace_source
  install_deps || rc=1
  if [ $rc -eq 0 ]; then
    build_app || rc=1
  fi
  if [ $rc -eq 0 ]; then
    start_app || rc=1
  fi
  if [ $rc -eq 0 ]; then
    verify_app || warn "服务已启动但验证有告警，请人工确认"
  fi

  if [ $rc -ne 0 ]; then
    err "升级未完成，新版本没有启动。"
    info "源码备份：$BACKUP_DIR/aomen-src-$STAMP.tar.gz"
    info "数据库备份：$BACKUP_DIR/lottery-$STAMP.sql"
    if confirm "是否回滚代码到升级前？" Y; then
      do_rollback 1
    else
      warn "未回滚。可稍后运行：bash $0 --rollback"
    fi
    return 1
  fi
  ok "全部完成：SQL ${SQL_EXECUTED} 个 + 代码 $(basename "$ZIP")"
  archive_zip
  info "浏览器请 Ctrl+F5 强刷，检查菜单与权限配置。"
  return 0
}

show_status() {
  step "当前状态"
  info "项目目录 : $PROJECT $([ -d "$PROJECT" ] && echo "($(du -sh "$PROJECT" 2>/dev/null | cut -f1))" || echo '(不存在)')"
  info "内存/Swap: $(free -m | awk '/^Mem:/{printf "mem %s/%s MB  ", $3, $2} /^Swap:/{printf "swap %s/%s MB", $3, $2}')"
  command -v swapon >/dev/null 2>&1 && {
    local sw; sw="$(swapon --show --noheadings 2>/dev/null | wc -l)"
    [ "$sw" -gt 0 ] && info "swap 设备 : $(swapon --show --noheadings 2>/dev/null | tr -s ' ' | tr '\n' ';')"
  }
  collect_sql_files
  if [ ${#SQL_FILES[@]} -eq 0 ]; then
    info "待执行 SQL: 无"
  else
    info "待执行 SQL: ${#SQL_FILES[@]} 个"
    local f
    for f in "${SQL_FILES[@]}"; do printf '            - %s\n' "$(basename "$f")"; done
  fi
  if [ ${#SQL_SKIPPED[@]} -gt 0 ]; then
    info "已跳过 SQL : ${#SQL_SKIPPED[@]} 个（匹配 $SQL_SKIP_PATTERN）"
    local sf
    for sf in "${SQL_SKIPPED[@]}"; do printf '            - %s\n' "$(basename "$sf")"; done
  fi
  local latest
  latest="$(find "$PACK_DIR" -mindepth 1 -maxdepth 1 -type f -name '*.zip' -printf '%T@\t%p\n' 2>/dev/null | sort -rn | head -n 1 | cut -f2-)"
  info "最新代码包: ${latest:-（无）}"
  info "代码包目录: $PACK_DIR"
  info "归档目录  : $PACK_DONE（已归档 $(find "$PACK_DONE" -mindepth 1 -maxdepth 1 -type f -name '*.zip' 2>/dev/null | wc -l) 个）"
  info "SQL 目录  : $SQL_DIR → $SQL_DONE"
  info "备份目录  : $BACKUP_DIR"
  info "服务属主  : ${APP_USER:-未识别}"
  if [ -n "${PM2_BIN:-}" ]; then
    info "pm2 进程   :"
    pm2_cmd status "$PM2_NAME" 2>/dev/null | sed 's/^/            /' || info "            （无 $PM2_NAME 进程）"
  else
    info "pm2        : 未找到"
  fi
  info "备份文件   : $(find "$BACKUP_DIR" -mindepth 1 -maxdepth 1 -type f 2>/dev/null | wc -l) 个（$BACKUP_DIR）"
}

menu() {
  while true; do
    printf '\n'
    printf '%s╔══════════════════════════════════════════════════════╗%s\n' "$C_CYA" "$C_RST"
    printf '%s║   qgTest 澳门看板 · 服务器升级                         ║%s\n' "$C_CYA" "$C_RST"
    printf '%s╠══════════════════════════════════════════════════════╣%s\n' "$C_CYA" "$C_RST"
    printf '%s║%s  1) 完整升级（执行 SQL + 升级代码包）                %s║%s\n' "$C_CYA" "$C_RST" "$C_CYA" "$C_RST"
    printf '%s║%s  2) 只执行 qgTest-files 下的 SQL                     %s║%s\n' "$C_CYA" "$C_RST" "$C_CYA" "$C_RST"
    printf '%s║%s  3) 只升级代码包                                     %s║%s\n' "$C_CYA" "$C_RST" "$C_CYA" "$C_RST"
    printf '%s║%s  4) 回滚（从 qgTest-backup 选源码包）                %s║%s\n' "$C_CYA" "$C_RST" "$C_CYA" "$C_RST"
    printf '%s║%s  5) 查看状态                                         %s║%s\n' "$C_CYA" "$C_RST" "$C_CYA" "$C_RST"
    printf '%s║%s  0) 退出                                             %s║%s\n' "$C_CYA" "$C_RST" "$C_CYA" "$C_RST"
    printf '%s╚══════════════════════════════════════════════════════╝%s\n' "$C_CYA" "$C_RST"
    printf '  请选择 [1]: '
    local sel=""; read -r sel || sel=""
    sel="${sel:-1}"
    case "$sel" in
      1) detect_mysql; detect_pm2; detect_app_user; setup_db_conn; flow_full ;;
      2) detect_mysql; setup_db_conn; backup_db; do_sql ;;
      3) detect_pm2; detect_app_user; flow_code_upgrade ;;
      4) detect_mysql; detect_pm2; detect_app_user; setup_db_conn; do_rollback ;;
      5) detect_pm2; detect_app_user; show_status ;;
      0) say "已退出"; exit 0 ;;
      *) warn "无效选项：$sel" ;;
    esac
  done
}

main() {
  parse_args "$@"
  init_env
  say "=================================================="
  say "  qgTest 澳门看板 · 服务器升级脚本"
  say "  日志：$LOG"
  say "=================================================="
  [ "$(id -u)" = 0 ] || warn "当前不是 root，pm2/swap/目录权限操作可能失败"

  case "$ACTION" in
    status)
      check_project
      detect_pm2; detect_app_user
      show_status
      ;;
    sql)
      detect_mysql
      setup_db_conn
      backup_db
      do_sql
      ;;
    code)
      check_project
      detect_pm2; detect_app_user
      flow_code_upgrade
      ;;
    full)
      detect_mysql; detect_pm2
      check_project
      detect_app_user
      setup_db_conn
      flow_full
      ;;
    rollback)
      detect_mysql; detect_pm2
      check_project
      detect_app_user
      setup_db_conn
      do_rollback
      ;;
    '')
      detect_pm2
      check_project
      detect_app_user
      menu
      ;;
  esac
}

main "$@"
