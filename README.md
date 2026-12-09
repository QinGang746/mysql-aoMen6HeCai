# mysql-aoMen6HeCai

按功能拆分的独立模块，每个功能自成一个脚本目录（以 `scripts/` 下的前缀区分），输出统一放 `data-history/`。

## 目录

```
mysql-aoMen6HeCai/
├── scripts/
│   ├── 03-fetch拉今年开奖数据.bat   双击运行：只拉今年（日常更新，快）
│   ├── 03-fetch拉全部开奖数据.bat      双击运行：2020 年到今年（首次/全量，慢）
│   ├── 03-fetch_data.py            功能一：调用接口拉取历史开奖数据
│   └── 03-fetch_config.json        功能一的接口配置（地址、请求头、输出文件名）
└── data-history/
    └── 历史开奖记录-{年份}.txt   功能一的输出
```

后续新工具沿用同一规则：同一种工具的文件共用一个编号前缀（如 `03-fetch_*` 整个工具都是 03），双击入口 bat 再带中文说明用途；配置独立、输出到 `data-history/`。

## 功能一：拉取历史开奖数据（fetch_*）

日常使用直接双击：
- `scripts\03-fetch拉今年开奖数据.bat`：只拉今年
- `scripts\03-fetch拉全部开奖数据.bat`：2020 年到今年（今年由脚本自动取当前年份，明年不用改）

命令行用法：
```
python scripts/03-fetch_data.py                     # 当前年份
python scripts/03-fetch_data.py --year 2025         # 指定年份
python scripts/03-fetch_data.py --years 2020-2026   # 年份范围
python scripts/03-fetch_data.py --years 2020,2022   # 年份列表
python scripts/03-fetch_data.py --since 2020        # 2020 年到今年
```
依赖：`pip install requests`。

- **增量合并**：按 `id` 只新增、不修改、不删除已有记录；写入先落临时文件再替换，中途失败不会损坏原文件。
- **原样保存**：字段保持接口返回（`id/year/qishu/date/num/shengxiao/wuxing/nyear/nqi`），不做加工。
  接口的 `nyear`（农历年）不可靠，下游需要时请用 `date` + 春节日期重新推算；
  2020 年部分记录（约 19 条）的 `num`/`shengxiao` 格式本身就异常，也是原样保留。
- **输出文件名**：由 `03-fetch_config.json` 的 `output.file_pattern` 决定，当前为 `历史开奖记录-{year}.txt`。
  改过命名后，旧命名的文件不会被合并，需自行处理。
- **接口很慢**：单个年份可能需要几分钟，超时时间 300 秒，可在 `03-fetch_config.json` 的 `timeout` 修改。
- **退出码**：0 全部成功；1 有年份失败（失败年份保留原文件）；2 参数错误。

## 功能二：生成用户账号 SQL（user_*）

```
scripts/
├── 05-user_gen_sql.py     读取配置、生成账号 SQL（密码用 bcrypt 哈希，SQL 里没有明文）
├── 05-user_config.json    账号配置（登录名、密码、角色、状态等；说明写在文件里的 _说明 字段）
└── 05-user_gen_sql生成账号SQL.bat    双击运行（参数同下，会透传）
```

```
python scripts/05-user_gen_sql.py                    # 按默认配置生成
python scripts/05-user_gen_sql.py --print            # 只打印，不写文件
python scripts/05-user_gen_sql.py --config x.json    # 指定配置
python scripts/05-user_gen_sql.py --out 路径/u.sql    # 指定输出文件（已存在会被覆盖）
```
依赖：`pip install bcrypt`。

- **配置**：`users` 里每个账号写 `username`，`password`（明文）或 `password_hash`（已有的 bcrypt 哈希）二选一，
  可选 `role`（super_admin/admin/user，默认 user）、`status`、`is_builtin`、`must_change_pwd`、`nickname`、`email`、`phone`、`remark`。
- **输出**：默认写到 `init-platformData/incremental-已有库增量/lottery_user-账号初始化.sql`，已存在则自动写成 `-v2`、`-v3`，不覆盖旧文件。
- **SQL 可重复执行**：`INSERT ... ON DUPLICATE KEY UPDATE`，登录名已存在就以配置为准更新密码/角色/状态，不存在就新增。
- **只生成不执行**：不连数据库，SQL 请自己用 `mysql --default-character-set=utf8mb4 -uroot -p < "文件"` 执行。
- **生成前会校验**并报错退出（退出码 2）：登录名重复（不区分大小写）、`admin` 不是超级管理员、内置账号不是超级管理员、
  角色/状态非法、密码和哈希不是二选一、哈希格式不对、密码超过 72 字节、登录名含特殊字符。
- **安全**：`05-user_config.json` 里的密码是明文，请妥善保管、不要提交到公开仓库；生成的 SQL 里的哈希同样属于凭据。
  每次运行都会重新随机加盐，同一个密码每次生成的哈希不同，这是正常的。
