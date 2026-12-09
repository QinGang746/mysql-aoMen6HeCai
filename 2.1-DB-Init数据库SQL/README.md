# init-platformData：新环境初始化 lottery 库

> **已有库升级（推荐）**：已经执行过 `lottery_01 ~ 07` 的库，依次执行
> `lottery_08_菜单权限升级.sql`、
> `lottery_09_整合版-手机端菜单-平台排序-登录检查扩展.sql`、
> `lottery_10-菜单敏感级别与系统管理分组.sql`、
> `lottery_11-登录会话有效期设置.sql`、
> `lottery_12-权限规则修正与系统授权.sql`、
> `lottery_13-重点关注数据雷达.sql`、
> `lottery_14-号码对照落库.sql`，即可升级到最新。
>
> `lottery_09_整合版-手机端菜单-平台排序-登录检查扩展.sql` 已整合原 09 / 10 / 17：
> 手机端 `mobile_visible` 标记统一、5 个来源 sheet 的平台排序号、登录检查操作审计表
> `conf_user_action_log`、登录检查 5 个页内 Tab 权限及已有页面授权回填。
> **不要分别再执行归档目录里的原 09 / 10 / 17 旧文件**（已归档到 `_archive-整合前脚本-20261117/`）。
> 执行前请备份 `conf_menu / conf_user_menu / conf_user_system_menu / conf_number_map / platform_info`。
>
> **菜单敏感级别**：`lottery_10-菜单敏感级别与系统管理分组.sql` 为 `conf_menu` 增加
> `menu_scope`，新增「系统管理」分组并把「登录检查」移入并标记为敏感菜单。
> 管理员默认看不到该分组/页面，也不能授予；超管在「权限配置 → 系统菜单」中维护。
>
> **会话有效期**：`lottery_11-登录会话有效期设置.sql` 新建 `conf_system_setting`，
> 写入默认 `session_ttl_days=7`；超管可在「登录检查」右上角调整为 1-30 天，仅影响新登录。
>
> **权限规则/系统授权**：`lottery_12-权限规则修正与系统授权.sql` 新建
> `conf_user_system_menu`，把系统权限与业务权限分开存储；并把 `dashboard.home`
> 修正为业务页面。用户授权只处理业务权限，系统权限在「系统授权」Tab 单独授予。
>
> **HTML 导出权限**：已并入 `lottery_12-权限规则修正与系统授权.sql`，为各业务页面增加
> `<pageCode>.export` action；已有页面授权的用户会回填导出 action。
>
> **重点关注/数据雷达**：`lottery_13-重点关注数据雷达.sql` 新建 `conf_insight_rule`
> 阈值规则表，新增「总览 → 重点关注」菜单和导出权限；不默认写 `conf_user_menu`。
>
> **号码对照落库**：`lottery_14-号码对照落库.sql` 新建 `conf_number_map`，落库 2020–2043
> 共 24 个农历年 × 49 个号码（1176 行），新增「配置管理 → 号码对照」菜单。
>
> **手机端权限**：手机端与电脑端共用同一套权限菜单，`mobile_visible` 不再参与访问控制。
> `lottery_09` 里的 `mobile_visible` 段只是可选的历史标记统一，不执行也不影响手机端访问；
> 该文件同时包含平台排序号数据更新。
>
> **登录检查扩展**：必须执行 `lottery_09_整合版-手机端菜单-平台排序-登录检查扩展.sql`
> 新建 `conf_user_action_log` 并补齐 5 个页内 Tab；不执行会导致审计、Tab 显示和处置动作异常。

只需按顺序执行 **6 个文件**（用 mysql 命令行，`--default-character-set=utf8mb4` 不能省，否则中文乱码）：

```
mysql --default-character-set=utf8mb4 -uroot -p < "lottery_01-建库建表(DDL).sql"
mysql --default-character-set=utf8mb4 -uroot -p < "lottery_02-01-插入数据-基础数据(lunar_calendar+draw_history+platform_info).sql"
mysql --default-character-set=utf8mb4 -uroot -p < "lottery_02-02-插入数据-预测记录(prediction_record)-第1部分.sql"
mysql --default-character-set=utf8mb4 -uroot -p < "lottery_02-03-插入数据-预测记录(prediction_record)-第2部分.sql"
mysql --default-character-set=utf8mb4 -uroot -p < "lottery_02-04-插入数据-预测记录(prediction_record)-第3部分.sql"
mysql --default-character-set=utf8mb4 -uroot -p < "lottery_02-05-插入数据-预测记录(prediction_record)-第4部分.sql"
```

> 以上 6 个文件只负责建库和基础数据；全新环境完成后，还要按部署手册继续执行
> `lottery_07`、`lottery_08`、`lottery_09`、`lottery_10`、`lottery_11`、`lottery_12`、`lottery_13`、`lottery_14`。

| 顺序 | 文件 | 内容 |
|---|---|---|
| 1 | `lottery_01-建库建表(DDL).sql` | 建库 + 5 张表的最终结构：`lunar_calendar`、`draw_history`、`platform_info`、`prediction_record`、`conf_user_account`（用户账号表） |
| 2 | `lottery_02-01-插入数据-基础数据(...).sql` | `lunar_calendar` / `draw_history` / `platform_info`：24 / 2427 / 121 行 |
| 3~6 | `lottery_02-02 ~ 05-插入数据-预测记录(prediction_record)-第1~4部分.sql` | `prediction_record` 共 26637 行，按原 8 条 INSERT 两两一组分成 4 份（每份约 2MB）；第 05 个文件末尾还有 `conf_user_account` 4 行和校验语句 |

## 平台表和预测记录表的 id 关联
- `prediction_record.platform_id` → `platform_info.id`；口径：`platform_name = plat_name` 且 `channel_name = plat_predict_name`。
- 数据文件里 `platform_info` 带固定 id 导入，`prediction_record.platform_id` 也是对应的固定值，**两表一次对齐，不依赖执行顺序**。
- 没有建外键（和现有库一致），所以：新增平台直接 `INSERT`（不写 id，自动从 122 递增）；**不要对已有平台 id 做重排**，否则 `platform_id` 会错位。
- 导入后末尾的校验语句：关联断链数应为 0。

## 注意
- DDL 用 `CREATE TABLE IF NOT EXISTS`，表已存在会被跳过；DML 只能对空表执行一次。
- DML 已拆成 5 个文件（单个最大约 2MB），请按 `lottery_02-01` ~ `lottery_02-05` 顺序执行；原 8.3MB 单文件归档在 `_archive-原始单文件-请勿执行/` 下（`.sql.bak`，勿执行），拆分脚本为 `scripts/split_init_dml_02.py`。
- 数据文件是当时从已确认的库里导出的（用的导出脚本已不再沉淀，放在 `_archive-不再沉淀的脚本/`，项目根目录下）；之后库里数据有变化，本文件不会自动更新。

## 用户账号表 conf_user_account
- 角色：`super_admin` 超级管理员 / `admin` 管理员 / `user` 普通用户；登录名不区分大小写，全库唯一。
- 数据文件里带了 4 个账号（密码只以 bcrypt 哈希保存，文件里没有明文）：

  | 登录名 | 角色 | 初始密码 |
  |---|---|---|
  | `admin` | 超级管理员（内置） | `Ab123456` |
  | `刚总` | 超级管理员 | `Ab123456` |
  | `小猪` | 管理员 | `123456` |
  | `刘大漂亮` | 普通用户 | `123456` |

  4 个账号的“下次登录必须改密码”(`must_change_pwd`) 都是 1，需要应用层读取该标志才会强制改密。
  **这些是弱密码，且写在本文档里：上线/对外开放前必须修改**，修改方法：生成新的 bcrypt 哈希后
  `UPDATE conf_user_account SET password_hash='<哈希>', password_changed_at=NOW() WHERE username='...';`
- 数据文件里的哈希属于凭据，请注意保管这个文件，不要提交到公开仓库。
- 密码只存哈希，不存明文；“内置账号不可删除/停用/降级”等规则要在应用层校验，表里只约束 admin 必须是超级管理员。

## 登录会话与菜单权限（增量）
- 文件：`lottery_07-登录会话与菜单权限表.sql`，适用于**已经建好的库**，执行一次即可；重复执行不会清空已有授权。
- 新增表：
  - `conf_user_session`：在线会话（单账号单会话/被迫下线）
  - `conf_user_login_log`：登录记录（成功/失败、IP、UA、原因）
  - `conf_menu`：菜单/页面定义
  - `conf_user_menu`：用户-菜单授权
  - `conf_user_menu_log`：授权变更日志
- 初始化内容：写入当前侧边栏的菜单；按角色默认授权：
  - `super_admin`：全部启用菜单
  - `admin`：除「用户管理 / 权限配置」外的全部启用菜单
  - `user`：总览、历史数据、平台预测
- 可重复执行：会同步菜单名称，并删除已下线的「开奖录入」菜单及其授权。
- 执行示例：
  ```
  mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_07-登录会话与菜单权限表.sql"
  ```

## 其他目录
- `query/`：查询用 SQL（如平台表中文别名查询）。
- `incremental-已有库增量/`：给**已经建好库**的环境补表用的增量脚本（新环境不需要，01/02 已包含）。
- `_archive-整合前的分步脚本/`：整合前的 01~12 分步脚本、合并版和旧 README，仅留档，请勿再执行。
- `_archive-整合前脚本-20261117/`：已合并进 `lottery_09_整合版-手机端菜单-平台排序-登录检查扩展.sql` 的原 09 / 10 / 17 脚本，仅留档，请勿再执行。

## 菜单敏感级别（增量）
- 文件：`lottery_10-菜单敏感级别与系统管理分组.sql`。
- 给 `conf_menu` 增加 `menu_scope`（`business` / `system`），子项默认继承上级。
- 新增 `group.system`「系统管理」分组，并把 `config.loginCheck` 移入、标记为 `system`。
- 管理员在权限配置里看不到系统分组/页面，也不能授予；超管在「权限配置 → 系统菜单」里维护敏感级别。
- 敏感标记不会自动收回历史授权；脚本末尾会列出非超管的登录检查授权，按需处理。
- 幂等，可重复执行；不会删除已有授权。升级前建议备份 `conf_menu / conf_user_menu`。
- 执行示例：
  ```
  mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_10-菜单敏感级别与系统管理分组.sql"
  ```

## 登录会话有效期设置（增量）
- 文件：`lottery_11-登录会话有效期设置.sql`。
- 新建 `conf_system_setting`，写入默认 `session_ttl_days=7`（范围 1-30 天）。
- 超管在「登录检查」右上角「会话 N 天」调整；仅影响新登录，已登录会话保留原到期时间。
- 幂等，可重复执行；不会修改已有会话。
- 执行示例：
  ```
  mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_11-登录会话有效期设置.sql"
  ```

## 权限规则修正与系统授权（增量）
- 文件：`lottery_12-权限规则修正与系统授权.sql`。
- 新建 `conf_user_system_menu`：系统权限与业务权限分开存储。
- 业务页面后来变成 system 时，原 `conf_user_menu` 授权保留但被锁定；超管通过「系统授权」显式授权后才放行。
- 修正 `dashboard.home` 为 `business`，保证普通用户「总览」分组默认可用。
- 按本地 `platform_info` 分类回填线上为空的 `source_sheet`（121 条映射，只填空值，不覆盖已有分类）；末尾会列出仍未匹配的平台。
- 幂等，可重复执行；不会删除已有业务授权。
- 执行示例：
  ```
  mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_12-权限规则修正与系统授权.sql"
  ```

## HTML 导出权限（已并入 lottery_12）
- 已合并进 `lottery_12-权限规则修正与系统授权.sql` 第 4 部分，不需要单独执行。
- 为首页、开奖历史、走势图、频率统计、遗漏统计、平台相关页面、重点推荐、预测数据增加 `导出 HTML` action 权限。
- 权限配置中显示在各页面下的「操作权限」，可单独勾选/取消。
- 已有页面授权的用户会回填导出 action，避免升级后按钮消失。

## 重点关注 / 数据雷达（增量）
- 文件：`lottery_13-重点关注数据雷达.sql`。
- 新建 `conf_insight_rule`：遗漏分类（号码/生肖/波色/头数/尾数/五行/大小/单双）默认阈值 30 期；平台连中 25、连断 4。阈值可在页面右上角「阈值设置」调整（仅超管）。
- 新增菜单 `overview.insights`（总览 → 重点关注，`/insights`）和 `overview.insights.export` 导出 action；不默认写 `conf_user_menu`。
- 已有页面授权的用户会回填导出 action。
- 幂等，可重复执行；阈值已有值不会被重置。
- 执行示例：
  ```
  mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_13-重点关注数据雷达.sql"
  ```

## 号码对照落库（增量）
- 文件：`lottery_14-号码对照落库.sql`。
- 新建 `conf_number_map`，按农历年存 1–49 号码的生肖/波色；覆盖 2020–2043 共 24 年，1176 行。
- 数据从 `1.3-逻辑整理记录/波色号码对照表.xlsx` 生成；生成脚本 `scripts/gen_number_map_sql.mjs`。
- 新增「配置管理 → 号码对照」菜单 `config.numberMap`（`/config/number-map`），不默认写 `conf_user_menu`。
- 重点关注接口优先读取本表；表不存在时回退内置公式。
- 幂等，可重复执行。
- 执行示例：
  ```
  mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_14-号码对照落库.sql"
  ```

## 号码对照五行（增量）
- 文件：`lottery_13-号码对照五行.sql`（2026-11-23 在线上已执行）。
- 给 `conf_number_map` 增加 `wuxing` 列（`AFTER color`），并按号码固定映射填入五行（与农历年份无关）：
  1水 2火 3火 4金 5金 6土 7土 8木 9木 10火 / 11火 12金 13金 14水 15水 16木 17木 18火 19火 20土 /
  21土 22水 23水 24木 25木 26金 27金 28土 29土 30水 / 31水 32火 33火 34金 35金 36土 37土 38木 39木 40火 /
  41火 42金 43金 44水 45水 46木 47木 48火 49火。
- 数据来源：`1.3-逻辑整理记录/波色号码对照表.xlsx`（2020–2043 各农历年均新增五行行，各年份相同）。
- 一条 `UPDATE ... CASE num` 覆盖全部 1176 行；幂等可重复执行（列已存在时跳过 ALTER）。
- 校验口径：金 240 / 木 240 / 水 216 / 火 288 / 土 192（×24 年）。
- 执行示例：
  ```
  mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_13-号码对照五行.sql"
  ```
- 序号说明：本目录实际序号到 `lottery_12-数据雷达-全量整合.sql` 为止（已吸收归档目录 13~20 系列），
  本文件从 13 重新计数，与文首升级清单里提到的旧 `lottery_13/14`（归档件）不是同一编号体系。

## 预测记录唯一键调整（增量）
- 文件：`lottery_08-预测记录唯一键去掉来源sheet.sql`，适用于已经建好的库，执行一次。
- 调整原因：同一个平台/栏目可能在不同 sheet 之间移动，唯一键不应包含 `source_sheet`。
- 新唯一键：`draw_date + issue_number + platform_name + channel_name`；
  旧唯一键：`draw_date + source_sheet + issue_number + platform_name + channel_name`。
- 执行前请先备份 `prediction_record`。脚本会先查询新键下的重复数据，再按「未删除优先、id 最大」保留一条、删除其余重复，最后替换唯一索引。
- 执行示例：
  ```
  mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_08-预测记录唯一键去掉来源sheet.sql"
  ```

> **历史增量说明**：以下「多端登录与手机菜单」「预测查看菜单」是旧版分步脚本记录，
> 相关结构/菜单已并入 `lottery_07` / `lottery_08`，当前新环境不要单独执行；
> 当前最新增量见文首 `lottery_09` / `lottery_10` / `lottery_11` / `lottery_12` / `lottery_13` / `lottery_14`。

## 多端登录与手机菜单（增量）
- 文件：`lottery_09-多端登录与手机菜单.sql`，适用于已经建好的库，执行一次。
- 登录槽位：同一账号允许 1 个电脑端（desktop）+ 1 个手机端（mobile）同时在线；同类型新登录会踢掉旧会话。
- 新增字段：
  - `conf_user_session.device_type` + `idx_user_device_active`；
  - `conf_user_login_log.device_type`；
  - `conf_menu.mobile_visible`（手机端是否显示）。
- 手机端默认隐藏：预测数据（录入）、生肖提取器、开奖数据（同步）、平台优劣、用户管理、权限配置。用户管理/权限配置写死为「电脑端 + 超级管理员」可见。
- 执行示例：
  ```
  mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_09-多端登录与手机菜单.sql"
  ```
- 部署顺序：**先执行 SQL，再部署新代码并重启服务**（新代码依赖上述字段）。

## 预测查看菜单（增量）
- 文件：`lottery_10-新增预测查看菜单.sql`，适用于已经建好的库，执行一次（可重复执行）。
- 在「数据维护」一级分组下新增二级菜单「预测查看」：`platform.view` → `/platform/view`，排序 5（位于「预测数据（录入）」上面），手机端可见。
- **不默认给任何账号授权**：非超级管理员需要在「配置管理 → 权限配置」中手动勾选；超级管理员不依赖授权记录，始终可见。
- 接口 `GET /api/platform/view?date=YYYY-MM-DD` 使用权限码 `platform.view`。
- 执行示例：
  ```
  mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_10-新增预测查看菜单.sql"
  ```

## 07~10 整合版（可选）
- 文件：`lottery_07-10-整合版.sql`，把 `07 / 08 / 09 / 10` 四个增量按依赖顺序合并为一个脚本；原始 4 个文件保留，仍可单独执行。
- 适用：已经执行过 `lottery_01 ~ 06` 基础表的库。执行前备份：`prediction_record`、`conf_user_session`、`conf_user_login_log`、`conf_menu`、`conf_user_menu`。
- 脚本内容：
  - 创建会话/登录记录/菜单/授权表，初始化菜单与角色默认授权；
  - 旧库缺少的 `device_type` / `mobile_visible` 字段和 `idx_user_device_active` 索引会自动补齐，已存在则跳过；
  - 按新唯一键清理 `prediction_record` 重复数据，并替换 `uk_record`；
  - 清理同一账号、同一设备类型下的重复活跃会话（保留 1 desktop + 1 mobile）；
  - 新增「预测查看」菜单，**不默认授权**。
- 注意：`08` 的去重、`09` 的同设备会话清理会按脚本逻辑执行；建议执行一次，重复执行前请确认。`07` 的默认授权逻辑会补齐角色默认菜单，但已排除 `platform.view`。
- 执行示例：
  ```
  mysql --default-character-set=utf8mb4 -uroot -p lottery < "lottery_07-10-整合版.sql"
  ```

## 阈值设置与平台提取器（需求 17）
- 文件：`lottery_17-阈值设置与平台提取器.sql`（整合原 `lottery_23` + `lottery_24`，原文件已归档到 `历史被整合的SQL-临时可删`）。
- 内容：
  - `conf_insight_rule_sys` 新增 `contrarian.minN`（反向明灯样本门槛，默认 30），并给 `rule_group` 枚举补 `contrarian`（原库只有 7 组，不补会报 Data truncated）。
  - 平台提取器：菜单（页面 + 3 个 Tab + 4 个操作权限）、`conf_entry_check_type`、`conf_entry_check_stage`、`conf_fetch_task.trigger_type` 增加 `entrycheck`。
- 幂等，可重复执行；执行：`node scripts/apply_sql_file.mjs "lottery_17-阈值设置与平台提取器.sql"`。

## 重点关注平台标签（lottery_18）
- 文件：`lottery_18-重点关注平台标签.sql`。
- `platform_info` 增加 `plat_focus`（1=重点关注平台，0=普通）和索引 `idx_plat_focus`。
- 用于「平台信息 / 生肖提取器 / 平台优劣 / 平台预测 / 历史比例 / 重点推荐-是否上车」的「重点关注平台」Tab 过滤。
- 幂等，可重复执行；执行：`node scripts/apply_sql_file.mjs "lottery_18-重点关注平台标签.sql"`。
