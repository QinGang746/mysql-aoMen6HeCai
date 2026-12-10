#!/usr/bin/env bash
# 07-autofetch-cron.sh - 服务器端：一键配置「自动采集」定时任务
#
# 由 07-autofetch-cron自动采集定时.bat -> 07-autofetch-cron.ps1 上传并执行。
#
# 做的事：
#   1. 检查项目 .env.local 里的 AUTOFETCH_CRON_SECRET，没有就自动生成并追加
#   2. 按需要重启 pm2（让新密钥生效）
#   3. 更新数据库 conf_system_setting：autofetch_times / autofetch_enabled
#   4. 写入 crontab：按时间点生成 curl 调用（自动去重，先备份原 crontab）
#   5. 可选 --test：立刻触发一次采集
#
# 环境变量（由 ps1 注入，均可省略）：
#   QG_PROJECT     项目目录（含 .env.local / package.json）
#   QG_PM2_NAME    pm2 进程名
#   QG_PORT        应用端口
#   QG_MYSQL_HOME  MySQL 安装目录（用于找 mysql 客户端）
#   QG_TIMES       采集时间点，逗号分隔 HH:MM
#   QG_ENABLED     总开关 1/0
#   QG_LOG         cron 日志文件
#   QG_RESTART     配好后是否重启 pm2：1/0
#
# 参数：
#   --test     配置完成后立即触发一次采集（真实拉取，耗时可能几分钟）
#   --disable  关闭定时（总开关置 0 + 删除 crontab 行）
#   --show     只显示当前配置，不做任何修改

set -uo pipefail

PROJECT_DIR="${QG_PROJECT:-/usr/qgTest/2.1.0-aoMenProduct}"
PM2_NAME="${QG_PM2_NAME:-aomen}"
APP_PORT="${QG_PORT:-3000}"
MYSQL_HOME="${QG_MYSQL_HOME:-/usr/qgTest/1.1.0-Mysql8.4.13}"
TIMES="${QG_TIMES:-09:30,12:30,15:30,17:30,19:30,20:30}"
ENABLED="${QG_ENABLED:-1}"
LOG_FILE="${QG_LOG:-/var/log/autofetch-cron.log}"
RESTART_PM2="${QG_RESTART:-1}"

ENV_FILE="$PROJECT_DIR/.env.local"
CRON_MARK="# aomen-autofetch-cron"
CRON_PATTERN="api/system/autofetch/cron"

ACTION="install"
TEST_NOW=0
QUERY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --test)    TEST_NOW=1 ;;
    --disable) ACTION="disable" ;;
    --show)    QUERY="config" ;;
    --query)
      shift
      [ $# -gt 0 ] || { printf '[错误] --query 缺少分类\n' >&2; exit 2; }
      QUERY="$1"
      ;;
    -*)        printf '[错误] 未知参数：%s\n' "$1" >&2; exit 2 ;;
  esac
  shift
done
case "$QUERY" in
  ''|config|tasks|pending|platforms|recent|today|log) ;;
  *) printf '[错误] 不支持的查询分类：%s（可选 config/tasks/pending/platforms/recent/today/log）\n' "$QUERY" >&2; exit 2 ;;
esac

say()  { printf '%s\n' "$*"; }
ok()   { printf '      [OK] %s\n' "$*"; }
info() { printf '      %s\n' "$*"; }
warn() { printf '      [提示] %s\n' "$*"; }
die()  { printf '\n[错误] %s\n' "$*" >&2; exit 1; }

# ---------- 基础校验 ----------
validate_times() {
  if ! printf '%s' "$TIMES" | grep -Eq '^([01][0-9]|2[0-3]):[0-5][0-9](,([01][0-9]|2[0-3]):[0-5][0-9])*$'; then
    die "采集时间点格式不对：$TIMES（应为 HH:MM,HH:MM,...，例如 09:30,12:30）"
  fi
}

[ -f "$ENV_FILE" ] || die "找不到 $ENV_FILE，请确认 QG_PROJECT 指向项目目录"
[ -n "$APP_PORT" ] || die "应用端口为空"
validate_times

env_get() {
  grep -E "^${1}=" "$ENV_FILE" 2>/dev/null | tail -n 1 | cut -d= -f2- | tr -d '\r' \
    | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}

find_mysql() {
  if [ -x "$MYSQL_HOME/bin/mysql" ]; then printf '%s' "$MYSQL_HOME/bin/mysql"; return 0; fi
  if command -v mysql >/dev/null 2>&1; then command -v mysql; return 0; fi
  return 1
}

DB_HOST="$(env_get DB_HOST)"; DB_HOST="${DB_HOST:-127.0.0.1}"
DB_PORT="$(env_get DB_PORT)"; DB_PORT="${DB_PORT:-3306}"
DB_USER="$(env_get DB_USER)"; DB_USER="${DB_USER:-root}"
DB_PASSWORD="$(env_get DB_PASSWORD)"
DB_NAME="$(env_get DB_NAME)"; DB_NAME="${DB_NAME:-lottery}"

MYSQL_BIN="$(find_mysql)" || die "找不到 mysql 客户端，请检查 QG_MYSQL_HOME 或在服务器安装 mysql 客户端"

run_sql_mode() {
  local flags="$1" sql="$2"
  if [ -n "$DB_PASSWORD" ]; then
    MYSQL_PWD="$DB_PASSWORD" "$MYSQL_BIN" -h "$DB_HOST" -P "$DB_PORT" -u "$DB_USER" "$DB_NAME" $flags -e "$sql"
  elif [ -r /home/admin/.my.cnf ]; then
    "$MYSQL_BIN" --defaults-file=/home/admin/.my.cnf -h "$DB_HOST" -P "$DB_PORT" -u "$DB_USER" "$DB_NAME" $flags -e "$sql"
  else
    "$MYSQL_BIN" -h "$DB_HOST" -P "$DB_PORT" -u "$DB_USER" "$DB_NAME" $flags -e "$sql"
  fi
}

# 批量/脚本用：TSV，无表头
run_sql() { run_sql_mode "-N -B" "$1"; }

# 人看：带表头对齐
run_sql_table() { run_sql_mode "" "$1"; }

get_secret() {
  env_get AUTOFETCH_CRON_SECRET
}

ensure_secret() {
  local cur new
  cur="$(get_secret)"
  if [ -n "$cur" ]; then
    SECRET="$cur"
    info "密钥：已存在（长度 ${#SECRET}），复用"
    return 0
  fi
  if command -v openssl >/dev/null 2>&1; then
    new="$(openssl rand -hex 32)"
  else
    new="$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  fi
  [ -n "$new" ] || die "生成 cron 密钥失败（openssl/urandom 不可用）"
  # 原文件末尾没有换行时先补一个，避免拼到上一行
  if [ -s "$ENV_FILE" ] && [ -n "$(tail -c 1 "$ENV_FILE" 2>/dev/null)" ]; then
    printf '\n' >> "$ENV_FILE"
  fi
  printf 'AUTOFETCH_CRON_SECRET=%s\n' "$new" >> "$ENV_FILE"
  SECRET="$new"
  NEW_SECRET=1
  ok "密钥：已生成并写入 .env.local（长度 ${#SECRET}，内容不打印）"
}

restart_pm2() {
  if [ "$RESTART_PM2" != "1" ]; then
    warn "按配置跳过 pm2 重启；若刚新增了密钥，请手动执行：pm2 restart $PM2_NAME --update-env"
    return 0
  fi
  if ! command -v pm2 >/dev/null 2>&1; then
    warn "找不到 pm2，跳过重启；请手动执行：pm2 restart $PM2_NAME --update-env"
    return 0
  fi
  info "重启 pm2 进程 $PM2_NAME（站点会中断约 1-2 秒）…"
  if pm2 restart "$PM2_NAME" --update-env >/dev/null 2>&1; then
    ok "pm2 已重启，新密钥已生效"
  else
    warn "pm2 重启失败，请手动执行：pm2 restart $PM2_NAME --update-env"
  fi
}

update_db() {
  local enabled="$1"
  if run_sql "INSERT INTO conf_system_setting (setting_key, setting_value) VALUES ('autofetch_times', '$TIMES'), ('autofetch_enabled', '$enabled') ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value);" >/dev/null; then
    ok "数据库：autofetch_times=$TIMES，autofetch_enabled=$enabled"
  else
    die "更新数据库 conf_system_setting 失败（检查 .env.local 里的 DB_* 配置）"
  fi
}

# 把 HH:MM 列表按分钟聚合，输出 "分钟 小时1,小时2..."
build_cron_specs() {
  printf '%s\n' "$TIMES" | tr ',' '\n' | awk -F: '{print $2, $1}' | sort -n | awk '
    { if ($1 != prev) { if (prev != "") print prev, hs; prev = $1; hs = $2 } else { hs = hs "," $2 } }
    END { if (prev != "") print prev, hs }'
}

cron_log_path() {
  local f="$LOG_FILE"
  if ! touch "$f" 2>/dev/null; then
    f="$HOME/autofetch-cron.log"
    touch "$f" 2>/dev/null || die "无法创建 cron 日志文件：$LOG_FILE（也没有权限写 $HOME）"
    warn "无权限写 $LOG_FILE，日志改用 $f"
  fi
  printf '%s' "$f"
}

install_cron() {
  local specs log tmp m hs
  specs="$(build_cron_specs)" || die "生成 cron 时间失败"
  [ -n "$specs" ] || die "没有可用的采集时间点"
  log="$(cron_log_path)"

  # 先备份
  crontab -l > "$HOME/crontab.autofetch.$(date +%Y%m%d-%H%M%S).bak" 2>/dev/null || true

  tmp="$(mktemp)" || die "mktemp 失败"
  crontab -l 2>/dev/null | grep -v "$CRON_PATTERN" > "$tmp" || true
  while read -r m hs; do
    [ -n "${m:-}" ] || continue
    printf '%s %s * * * curl -s -m 1800 -X POST -H "x-cron-secret: %s" http://127.0.0.1:%s/%s >> %s 2>&1 %s\n' \
      "$m" "$hs" "$SECRET" "$APP_PORT" "$CRON_PATTERN" "$log" "$CRON_MARK" >> "$tmp"
  done <<< "$specs"
  if crontab "$tmp"; then
    rm -f "$tmp"
    ok "crontab：已写入（日志 $log）"
  else
    rm -f "$tmp"
    die "写入 crontab 失败"
  fi
}

remove_cron() {
  local tmp
  crontab -l > "$HOME/crontab.autofetch.$(date +%Y%m%d-%H%M%S).bak" 2>/dev/null || true
  tmp="$(mktemp)" || die "mktemp 失败"
  crontab -l 2>/dev/null | grep -v "$CRON_PATTERN" > "$tmp" || true
  if crontab "$tmp"; then
    rm -f "$tmp"
    ok "crontab：已删除自动采集行"
  else
    rm -f "$tmp"
    die "清理 crontab 失败"
  fi
}

show_status() {
  say "项目目录   : $PROJECT_DIR"
  say "数据库     : $DB_USER@$DB_HOST:$DB_PORT/$DB_NAME"
  SECRET="$(get_secret)"
  if [ -n "$SECRET" ]; then say "cron 密钥  : 已设置（长度 ${#SECRET}）"; else say "cron 密钥  : 未设置（运行本脚本会自动生成）"; fi
  say "数据库设置 :"
  run_sql "SELECT CONCAT(setting_key, ' = ', setting_value) FROM conf_system_setting WHERE setting_key IN ('autofetch_enabled', 'autofetch_times') ORDER BY setting_key;" 2>/dev/null | sed 's/^/      /' || warn "读取 conf_system_setting 失败"
  say "当前 crontab："
  crontab -l 2>/dev/null | grep "$CRON_PATTERN" | sed 's/^/      /' || true
  if ! crontab -l 2>/dev/null | grep -q "$CRON_PATTERN"; then say "      （无自动采集定时）"; fi
}

# ---------- 查询分类（只读） ----------
query_config() { show_status; }

query_tasks() {
  say ""
  say "今日采集任务汇总（按触发类型 / 状态）"
  run_sql_table "SELECT trigger_type, status, COUNT(*) AS tasks, COALESCE(SUM(inserted),0) AS inserted, COALESCE(SUM(updated),0) AS updated, COALESCE(SUM(pending),0) AS pending, COALESCE(SUM(failed),0) AS failed FROM conf_fetch_task WHERE DATE(started_at)=CURDATE() GROUP BY trigger_type, status ORDER BY trigger_type, status;" 2>&1 | sed 's/^/      /'
  say ""
  say "最近 10 条任务"
  run_sql_table "SELECT id, task_no, trigger_type, status, source_total, inserted, updated, pending, failed, DATE_FORMAT(started_at,'%m-%d %H:%i') AS started FROM conf_fetch_task ORDER BY id DESC LIMIT 10;" 2>&1 | sed 's/^/      /'
}

query_pending() {
  local n
  n="$(run_sql "SELECT COUNT(*) FROM conf_fetch_pending WHERE flushed_at IS NULL;" 2>/dev/null || echo 0)"
  say ""
  say "挂起区（未落库）：${n:-0} 条"
  say ""
  run_sql_table "SELECT draw_no AS issue, predict_type, COUNT(*) AS n, DATE_FORMAT(MIN(first_seen_at),'%m-%d %H:%i') AS first_seen FROM conf_fetch_pending WHERE flushed_at IS NULL GROUP BY draw_no, predict_type ORDER BY draw_no, predict_type;" 2>&1 | sed 's/^/      /'
}

query_platforms() {
  say ""
  say "启用栏目采集状态"
  run_sql_table "SELECT COUNT(*) AS total, SUM(DATE(api_last_fetch_at)=CURDATE()) AS fetched_today, SUM(api_last_fetch_at IS NULL OR DATE(api_last_fetch_at)<>CURDATE()) AS not_today, SUM(fetch_tag='可自动获取') AS tag_ok, SUM(fetch_tag='自动获取失败') AS tag_fail, SUM(fetch_tag='连接失败') AS conn_fail FROM platform_info WHERE deleted_at IS NULL AND plat_status=1 AND api_enabled=1;" 2>&1 | sed 's/^/      /'
  say ""
  say "今日未采到的栏目（最多 30 条）"
  run_sql_table "SELECT plat_name AS platform, plat_predict_name AS channel, plat_type, DATE_FORMAT(api_last_fetch_at,'%m-%d %H:%i') AS last_fetch, fetch_tag, LEFT(COALESCE(fetch_message,''),60) AS msg FROM platform_info WHERE deleted_at IS NULL AND plat_status=1 AND api_enabled=1 AND (api_last_fetch_at IS NULL OR DATE(api_last_fetch_at)<>CURDATE()) ORDER BY plat_name, plat_predict_name LIMIT 30;" 2>&1 | sed 's/^/      /'
}

query_recent() {
  say ""
  say "最近 10 条采集任务明细"
  run_sql_table "SELECT id, task_no, trigger_type, status, source_total, inserted, updated, pending, failed, DATE_FORMAT(started_at,'%m-%d %H:%i') AS started, LEFT(COALESCE(message,''),90) AS message FROM conf_fetch_task ORDER BY id DESC LIMIT 10;" 2>&1 | sed 's/^/      /'
}

query_today() {
  say ""
  say "今日写入的预测记录（按预测类型）"
  run_sql_table "SELECT predict_type, COUNT(*) AS n, SUM(hit_result='命中') AS hit, SUM(hit_result='未命中') AS miss, SUM(hit_result='待开奖') AS pending FROM prediction_record WHERE deleted_at IS NULL AND DATE(created_at)=CURDATE() GROUP BY predict_type ORDER BY n DESC;" 2>&1 | sed 's/^/      /'
  say ""
  say "今日写入的预测记录（按批次）"
  run_sql_table "SELECT COALESCE(import_batch,'(旧批次)') AS batch, COUNT(*) AS n FROM prediction_record WHERE deleted_at IS NULL AND DATE(created_at)=CURDATE() GROUP BY import_batch ORDER BY n DESC LIMIT 15;" 2>&1 | sed 's/^/      /'
}

query_log() {
  local f="$LOG_FILE"
  [ -r "$f" ] || f="$HOME/autofetch-cron.log"
  say ""
  if [ -r "$f" ]; then
    say "cron 日志（最近 50 行）：$f"
    tail -n 50 "$f" | sed 's/^/      /'
  else
    say "还没有 cron 日志：$LOG_FILE / $HOME/autofetch-cron.log"
    say "（说明定时还没到点，或 cron 没有成功触发过）"
  fi
}

# ---------- 主流程 ----------
say "=================================================="
say "  澳门看板 · 自动采集定时配置"
say "=================================================="
info "项目目录 : $PROJECT_DIR"
info "时间点   : $TIMES"

case "$QUERY" in
  config)    query_config;    exit 0 ;;
  tasks)     query_tasks;     exit 0 ;;
  pending)   query_pending;   exit 0 ;;
  platforms) query_platforms; exit 0 ;;
  recent)    query_recent;    exit 0 ;;
  today)     query_today;     exit 0 ;;
  log)       query_log;       exit 0 ;;
esac

case "$ACTION" in
  disable)
    update_db 0
    remove_cron
    say ""
    ok "已关闭自动采集定时（数据库开关=0，crontab 行已删除）"
    exit 0
    ;;
esac

NEW_SECRET=0
ensure_secret
if [ "$NEW_SECRET" = "1" ] || [ "$RESTART_PM2" = "1" ]; then
  restart_pm2
else
  info "密钥已存在且未要求重启，跳过 pm2 重启"
fi

update_db "$ENABLED"
install_cron

say ""
say "配置完成。"
info "页面路径：自动采集 → 采集监控 → 定时调度"
info "任务日志：自动采集 → 任务日志，触发列显示「定时」即为 cron 产生"
info "查看状态：07-autofetch-cron自动采集定时.bat --show"

if [ "$TEST_NOW" = "1" ]; then
  say ""
  info "立即触发一次采集（真实拉取，可能耗时几分钟）…"
  if command -v curl >/dev/null 2>&1; then
    curl -s -m 1800 -X POST -H "x-cron-secret: $SECRET" "http://127.0.0.1:$APP_PORT/$CRON_PATTERN" | head -c 4000
    say ""
    ok "已触发；结果见上（或到页面「任务日志」查看）"
  else
    warn "找不到 curl，未触发；可手动执行：curl -s -X POST -H \"x-cron-secret: 密钥\" http://127.0.0.1:$APP_PORT/$CRON_PATTERN"
  fi
fi

exit 0