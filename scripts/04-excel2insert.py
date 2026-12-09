# -*- coding: utf-8 -*-
"""
excel2insert：把「历史记录：YY年-MM月.xlsx」格式的预测 Excel 转成 MySQL INSERT 语句。

启动方式（推荐）: 双击或在命令行运行 04-excel2insert预测Excel转SQL.bat [额外参数]
直接运行:        python -I 04-excel2insert.py [--config 配置] [--input xlsx ...] [--output-dir 目录]
                                          [--name-pattern 命名规范] [--table 表名]

配置文件 04-excel2insert_config.json（与脚本同目录，可直接修改，相对路径以配置文件所在目录为准）:
    input.dir / input.files   输入目录 与 文件名通配列表（files 为空则取目录下全部 .xlsx）
    output.dir                输出目录（不存在会自动创建）
    output.name_pattern       输出文件命名规范，留空则使用默认规范
                              占位符: {start} 起始月 {end} 结束月 {table} 表名 {date} 运行时间 yyyyMMdd-HHmmss
    database / table          目标库、目标表
    batch_size                每条 INSERT 包含的行数

输出规则:
    - 同名文件已存在时不覆盖，自动追加 -v2、-v3 ...
    - 无法判定预测类型的行不写入 SQL，写入同名的 “-跳过记录.txt”
    - 同一次运行内唯一键重复的行只保留第一条
    - 语句使用 ON DUPLICATE KEY UPDATE，重复执行只会更新，不会重复插入

退出码: 0 成功；1 参数/配置/文件错误；2 没有可录入的数据
"""
import argparse
import datetime
import glob
import json
import os
import re
import sys
import unicodedata

import openpyxl

HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG_DEFAULT = os.path.join(HERE, "04-excel2insert_config.json")

# ---- 内置默认值（配置文件缺失或某项为空时使用）----
DEFAULTS = {
    "input": {"dir": "../../03-data/excel-source", "files": []},
    "output": {"dir": "../sql", "name_pattern": ""},
    "database": "lottery",
    "table": "prediction_record",
    "batch_size": 300,
}
DEFAULT_NAME_PATTERN = "insert_{table}_{start}_{end}.sql"

RESULTS = ("命中", "未命中")
ZODIAC = set("鼠牛虎兔龙蛇马羊猴鸡狗猪")
URL_OK = re.compile(r"^https?://[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+(:\d+)?(/\S*)?$")
NOTE = re.compile(r"^[（(]([^）)]*)[）)]\s*(.*)$")
MONTH_IN_NAME = re.compile(r"(\d{2})年-(\d{2})月")

COLUMNS = [
    "draw_date", "draw_year", "issue_number", "predict_type", "platform_name",
    "channel_name", "source_sheet", "url_display", "url_target",
    "prediction_content", "killed_content", "hit_result", "remark",
    "source_file", "source_row",
]
UPDATE_COLUMNS = [
    "hit_result", "prediction_content", "killed_content", "url_display", "url_target", "remark",
]


# ---------------- 配置 ----------------
def deep_merge(base, extra):
    out = json.loads(json.dumps(base))
    for k, v in (extra or {}).items():
        if isinstance(v, dict) and isinstance(out.get(k), dict):
            out[k] = deep_merge(out[k], v)
        elif v not in (None, ""):
            out[k] = v
    return out


def load_config(path):
    if path and os.path.exists(path):
        with open(path, encoding="utf-8-sig") as f:
            user = json.load(f)
        # 以 "_" 开头的键（如 _说明）只给人看，不参与配置
        user = {k: v for k, v in user.items() if not k.startswith("_")}
        base_dir = os.path.dirname(os.path.abspath(path))
    else:
        if path and path != CONFIG_DEFAULT:
            sys.exit(f"配置文件不存在: {path}")
        user, base_dir = {}, HERE
    cfg = deep_merge(DEFAULTS, user)
    cfg["_base"] = base_dir
    return cfg


def resolve(base, p):
    return p if os.path.isabs(p) else os.path.normpath(os.path.join(base, p))


# ---------------- 文本清理与类型判定 ----------------
def clean(v):
    """去掉零宽字符和所有空白（原表生肖之间有空格），返回清理后的文本或 None。"""
    if v is None:
        return None
    s = "".join(c for c in str(v) if unicodedata.category(c) != "Cf" and not c.isspace())
    return s or None


def parse_url(raw):
    raw = clean(raw)
    if raw is None:
        return None, None, None
    m = NOTE.match(raw)
    note, url = (m.group(1), m.group(2).strip()) if m else (None, raw)
    if URL_OK.match(url):
        return url, url, note
    return url, None, note


def predict_type(sheet, code, preds):
    n = len(preds[0]) if preds and preds[0] else 0
    head = code.split(".")[0]
    if sheet.startswith("其它"):
        return {"1": "波色", "2": "4肖", "3": "2肖", "4": "家野", "5": "大小"}.get(head)
    if n <= 1:  # 空或只有一个生肖：按所在 sheet 归类
        if sheet.startswith("4肖"):
            return {"1": "4肖", "2": "6肖", "3": "7肖"}.get(head)
        if sheet.startswith("9肖"):
            return "9肖"
    if n in (9, 8, 7, 6, 4):
        return f"{n}肖"
    return None


def parse_date(v):
    if isinstance(v, datetime.datetime):
        return v.date()
    if isinstance(v, datetime.date):
        return v
    s = str(v).strip()
    for fmt in ("%Y/%m/%d", "%Y-%m-%d", "%Y.%m.%d"):
        try:
            return datetime.datetime.strptime(s, fmt).date()
        except ValueError:
            pass
    return None


# ---------------- 读取 Excel ----------------
def load_workbook_records(src):
    """返回 (records, skipped)。records 中 missing_type 为 False 的才会写入 SQL。"""
    fname = os.path.basename(src)
    wb = openpyxl.load_workbook(src, read_only=True, data_only=True)
    records, skipped = [], []
    for ws in wb.worksheets:
        rows = [list(r) for r in ws.iter_rows(values_only=True)]
        if len(rows) < 36:
            continue
        maxc = max(len(r) for r in rows)
        rows = [r + [None] * (maxc - len(r)) for r in rows]
        hdr = rows[1]
        starts = [j for j, c in enumerate(hdr) if isinstance(c, str) and c.startswith("【")]
        other = ws.title.startswith("其它")
        for k, j in enumerate(starts):
            header = hdr[j]
            if "todo" in header.lower():  # 占位，表示平台不存在
                continue
            width = (starts[k + 1] - j) if k + 1 < len(starts) else (2 if other else 3)
            width = min(width, 4)
            code = header.split("】")[0][1:]
            rest = header.split("】", 1)[1].strip()
            parts = rest.split("->", 1)
            platform = parts[0].strip()
            channel = parts[1].strip() if len(parts) > 1 else None
            url_display, url_target, note = parse_url(rows[2][j])
            for r in range(5, 36):
                day = rows[r]
                vals = [clean(day[j + t]) if j + t < len(day) else None for t in range(width)]
                res_idx = next((i for i, v in enumerate(vals) if v in RESULTS), None)
                date = parse_date(day[6]) if day[6] else None
                if res_idx is None or date is None or not day[7]:
                    continue
                preds = [v for v in vals[:res_idx] if v]
                killed = [v for v in vals[res_idx + 1:] if v]
                ptype = predict_type(ws.title, code, preds)
                single = len(preds) == 0 or (len(preds) == 1 and len(preds[0]) == 1 and preds[0] in ZODIAC)
                rec = {
                    "draw_date": date.isoformat(), "draw_year": date.year,
                    "issue_number": str(day[7]).replace("期", "").strip(),
                    "predict_type": ptype, "platform_name": platform, "channel_name": channel,
                    "source_sheet": ws.title, "url_display": url_display, "url_target": url_target,
                    "prediction_content": "不明确" if single else "、".join(preds),
                    "killed_content": "、".join(killed) or None,
                    "hit_result": "未命中" if single else vals[res_idx],
                    "remark": note, "source_file": fname, "source_row": r + 1,
                }
                (records if ptype else skipped).append(rec)
    wb.close()

    # 只保留日期落在文件所属月份内的行（相邻月份文件的月末会重复写入下月前几天）
    m = MONTH_IN_NAME.search(fname)
    if m:
        month = f"20{m.group(1)}-{m.group(2)}"
        spill = sum(1 for r in records if r["draw_date"][:7] != month)
        if spill:
            print(f"  {fname}: 丢弃非本月行 {spill} 条（所属月份 {month}）")
        records = [r for r in records if r["draw_date"][:7] == month]
    return records, skipped


# ---------------- SQL 生成 ----------------
def sql_value(v):
    if v is None or v == "":
        return "NULL"
    if isinstance(v, bool):
        return "1" if v else "0"
    if isinstance(v, (int, float)):
        return str(v)
    return "'" + str(v).replace("\\", "\\\\").replace("'", "''") + "'"


def build_sql(records, cfg, source_label):
    table = cfg["table"]
    lines = [
        f"-- 由 excel2insert 从 {source_label} 生成，共 {len(records)} 条",
        f"-- 生成时间: {datetime.datetime.now():%Y-%m-%d %H:%M:%S}",
        f"USE {cfg['database']};",
        "SET NAMES utf8mb4;",
        "",
    ]
    cols_sql = ", ".join(COLUMNS)
    upd_sql = ", ".join(f"{c}=VALUES({c})" for c in UPDATE_COLUMNS) + ", updated_at=CURRENT_TIMESTAMP"
    size = max(1, int(cfg["batch_size"]))
    for s in range(0, len(records), size):
        chunk = records[s:s + size]
        values = ",\n".join(
            "(" + ", ".join(sql_value(r[c]) for c in COLUMNS) + ")" for r in chunk
        )
        lines.append(f"INSERT INTO {table} ({cols_sql}) VALUES\n{values}")
        lines.append(f"ON DUPLICATE KEY UPDATE {upd_sql};")
        lines.append("")
    return "\n".join(lines) + "\n"


def unique_path(path):
    if not os.path.exists(path):
        return path
    base, ext = os.path.splitext(path)
    i = 2
    while os.path.exists(f"{base}-v{i}{ext}"):
        i += 1
    return f"{base}-v{i}{ext}"


def render_name(pattern, cfg, start, end):
    now = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    name = pattern
    for k, v in {"{start}": start, "{end}": end, "{table}": cfg["table"], "{date}": now}.items():
        name = name.replace(k, v)
    return name


# ---------------- 主流程 ----------------
def collect_inputs(cfg, cli_inputs):
    if cli_inputs:
        files = [os.path.abspath(p) for p in cli_inputs]
    else:
        d = resolve(cfg["_base"], cfg["input"]["dir"])
        patterns = cfg["input"].get("files") or []
        if isinstance(patterns, str):
            patterns = [patterns]
        files = []
        if patterns:
            for p in patterns:
                files += glob.glob(os.path.join(d, p))
        else:
            files = glob.glob(os.path.join(d, "*.xlsx"))
        files = [f for f in files if not os.path.basename(f).startswith("~$")]
    files = sorted(set(os.path.abspath(f) for f in files))
    if not files:
        sys.exit("没有找到输入的 Excel 文件")
    for f in files:
        if not os.path.exists(f):
            sys.exit(f"文件不存在: {f}")
    return files


def main(argv=None):
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description="Excel 预测记录 -> MySQL INSERT")
    ap.add_argument("--config", default=CONFIG_DEFAULT, help="配置文件路径")
    ap.add_argument("--input", action="append", help="输入 xlsx（可多次指定，覆盖配置里的输入）")
    ap.add_argument("--output-dir", help="输出目录（覆盖配置）")
    ap.add_argument("--name-pattern", help="输出文件命名规范（覆盖配置）")
    ap.add_argument("--table", help="目标表名（覆盖配置）")
    args = ap.parse_args(argv)

    cfg = load_config(args.config)
    if args.output_dir:
        cfg["output"]["dir"] = args.output_dir
        cfg["_base"] = os.getcwd() if not os.path.isabs(args.output_dir) else cfg["_base"]
    if args.name_pattern:
        cfg["output"]["name_pattern"] = args.name_pattern
    if args.table:
        cfg["table"] = args.table

    inputs = collect_inputs(cfg, args.input)
    print(f"配置: {args.config if os.path.exists(args.config) else '内置默认'}")
    print(f"输入文件 {len(inputs)} 个")

    records, skipped = [], []
    for f in inputs:
        recs, skips = load_workbook_records(f)
        print(f"  {os.path.basename(f)}: 可录入 {len(recs)}，跳过 {len(skips)}")
        records += recs
        skipped += skips

    # 同一次运行内唯一键重复：保留第一条
    seen, unique = set(), []
    for r in records:
        key = (r["draw_date"], r["source_sheet"], r["issue_number"], r["platform_name"], r["channel_name"])
        if key in seen:
            continue
        seen.add(key)
        unique.append(r)
    dup = len(records) - len(unique)
    if dup:
        print(f"唯一键重复丢弃 {dup} 条")
    records = unique

    if not records:
        print("没有可录入的记录")
        return 2

    months = sorted({r["draw_date"][:7] for r in records})
    start, end = months[0], months[-1]
    pattern = cfg["output"].get("name_pattern") or DEFAULT_NAME_PATTERN
    out_dir = resolve(cfg["_base"], cfg["output"]["dir"])
    os.makedirs(out_dir, exist_ok=True)
    name = render_name(pattern, cfg, start, end)
    if not name.lower().endswith(".sql"):
        name += ".sql"
    dst = unique_path(os.path.join(out_dir, name))

    label = " + ".join(os.path.basename(f) for f in inputs)
    with open(dst, "w", encoding="utf-8", newline="\n") as f:
        f.write(build_sql(records, cfg, label))
    print(f"录入 {len(records)} 条 -> {dst}")

    if skipped:
        skip_path = dst[:-4] + "-跳过记录.txt"
        with open(skip_path, "w", encoding="utf-8", newline="\n") as f:
            f.write("以下记录无法判定预测类型，未写入 SQL，请人工核对原表\n")
            for r in skipped:
                f.write(f"{r['draw_date']}\t{r['source_file']}\t第{r['source_row']}行\t{r['source_sheet']}\t"
                        f"{r['platform_name']}\t{r['channel_name']}\t预测={r['prediction_content']!r}\n")
        print(f"跳过 {len(skipped)} 条 -> {skip_path}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit:
        raise
    except Exception as e:  # 统一输出错误，便于 bat 显示
        print(f"错误: {type(e).__name__}: {e}")
        sys.exit(1)
