# -*- coding: utf-8 -*-
"""
03-fetch_data.py —— 独立功能：调用接口拉取历史开奖数据，按年份写入 data-history/ 目录。

特点：
  - 完全独立，不依赖本项目以外的任何脚本；接口配置见同目录 03-fetch_config.json
  - 按 id 增量合并：只新增、不修改、不删除已有记录
  - 输出：data-history/历史开奖记录-{年份}.txt（文件名模板见 03-fetch_config.json 的 output.file_pattern），内容为按日期倒序、缩进格式化的 JSON 数组
  - 原样保存接口返回的字段（id/year/qishu/date/num/shengxiao/wuxing/nyear/nqi），不做任何加工
    （注意：接口返回的 nyear 不可靠，下游需要农历年请用日期 + 春节日期重新推算）

用法（在任意目录执行均可）：
  python scripts/03-fetch_data.py                  # 当前年份
  python scripts/03-fetch_data.py --year 2025      # 指定一个年份
  python scripts/03-fetch_data.py --years 2020-2026   # 年份范围
  python scripts/03-fetch_data.py --years 2020,2022,2026   # 年份列表
  python scripts/03-fetch_data.py --since 2020     # 2020 年到今年（自动取当前年份）

退出码：0 全部成功；1 有年份失败；2 参数错误
依赖：pip install requests
"""
import argparse
import json
import os
import sys
import tempfile
from datetime import datetime

import requests

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BASE_DIR = os.path.dirname(SCRIPT_DIR)
DATA_DIR = os.path.join(BASE_DIR, 'data-history')
CONFIG_FILE = os.path.join(SCRIPT_DIR, '03-fetch_config.json')


def load_config():
    with open(CONFIG_FILE, encoding='utf-8') as f:
        return json.load(f)


def parse_years(args):
    """解析 --year / --years，返回升序年份列表"""
    if args.years:
        years = set()
        for part in args.years.split(','):
            part = part.strip()
            if not part:
                continue
            if '-' in part:
                a, b = part.split('-', 1)
                a, b = int(a), int(b)
                if a > b:
                    raise ValueError('年份范围起点大于终点: %s' % part)
                years.update(range(a, b + 1))
            else:
                years.add(int(part))
        if not years:
            raise ValueError('--years 为空')
        return sorted(years)
    if args.since:
        now = datetime.now().year
        if args.since > now:
            raise ValueError('--since %d 晚于今年 %d' % (args.since, now))
        return list(range(args.since, now + 1))
    if args.year:
        return [args.year]
    return [datetime.now().year]


def fetch_year(cfg, year):
    """请求接口，返回记录列表；失败返回 None"""
    api = cfg['api']
    body = dict(api['body'])
    body['y'] = year
    print('[请求] %s  year=%d（接口响应较慢，请耐心等待...）' % (api['url'], year))
    try:
        r = requests.post(api['url'], json=body, headers=api['headers'],
                          timeout=api.get('timeout', 300))
        r.raise_for_status()
        data = r.json()
    except Exception as e:
        print('[失败] year=%d: %s' % (year, e))
        return None
    records = data if isinstance(data, list) else data.get('data', data.get('list', []))
    if not isinstance(records, list):
        print('[失败] year=%d: 接口返回格式无法识别' % year)
        return None
    bad = [r for r in records if not isinstance(r, dict) or 'id' not in r or 'date' not in r]
    if bad:
        print('[失败] year=%d: %d 条记录缺少 id/date 字段，已放弃本次写入' % (year, len(bad)))
        return None
    other = sum(1 for r in records if r.get('year') not in (None, year))
    if other:
        print('[警告] year=%d: 返回数据中有 %d 条记录的 year 字段不是 %d' % (year, other, year))
    print('[成功] year=%d 返回 %d 条记录' % (year, len(records)))
    return records


def load_existing(path):
    if not os.path.exists(path):
        return []
    with open(path, encoding='utf-8') as f:
        return json.load(f)


def save_records(records, path):
    """先写临时文件再替换，避免写到一半中断损坏原文件"""
    records.sort(key=lambda r: r.get('date', ''), reverse=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), suffix='.tmp')
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as f:
            json.dump(records, f, ensure_ascii=False, indent=2)
        os.replace(tmp, path)
    except Exception:
        if os.path.exists(tmp):
            os.remove(tmp)
        raise


def run_year(cfg, year):
    os.makedirs(DATA_DIR, exist_ok=True)
    target = os.path.join(DATA_DIR, cfg['output']['file_pattern'].format(year=year))
    new_records = fetch_year(cfg, year)
    if new_records is None:
        print('[跳过] year=%d 保留现有数据' % year)
        return False
    existing = load_existing(target)
    exist_ids = {r['id'] for r in existing}
    added = 0
    for r in new_records:
        if r['id'] not in exist_ids:
            existing.append(r)
            exist_ids.add(r['id'])
            added += 1
    if added == 0 and os.path.exists(target):
        print('[无变化] year=%d 无新记录（共 %d 条）' % (year, len(existing)))
        return True
    save_records(existing, target)
    print('[保存] year=%d 新增 %d 条，累计 %d 条 -> %s' % (year, added, len(existing), target))
    return True


def main():
    ap = argparse.ArgumentParser(description='拉取历史开奖数据到 data-history/ 目录')
    g = ap.add_mutually_exclusive_group()
    g.add_argument('--year', type=int, help='指定单个年份，如 2025')
    g.add_argument('--years', help='年份范围或列表，如 2020-2026 或 2020,2022')
    g.add_argument('--since', type=int, help='从某年起到今年（自动取当前年份），如 2020')
    args = ap.parse_args()
    try:
        years = parse_years(args)
    except ValueError as e:
        print('[参数错误] %s' % e)
        sys.exit(2)

    cfg = load_config()
    print('=' * 50)
    print('  数据拉取  %s  年份: %s' % (datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
                                     ','.join(map(str, years))))
    print('  输出目录: %s' % DATA_DIR)
    print('=' * 50)
    failed = [y for y in years if not run_year(cfg, y)]
    print('=' * 50)
    if failed:
        print('完成，失败年份: %s' % ','.join(map(str, failed)))
        sys.exit(1)
    print('完成，全部成功')


if __name__ == '__main__':
    main()
