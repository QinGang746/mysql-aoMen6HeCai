# iOS 云构建说明（无 Mac + 免费 Apple ID）

> 目标：把 `mysql-aoMen6HeCai-product-app` 装到 iPhone 13 上，不通过浏览器。
> 现实限制：iPhone 只能装 **IPA**，而 IPA 必须用 macOS + Xcode 生成；本机是 Windows。
> 方案：用 **GitHub Actions 的 macOS runner** 生成**未签名 IPA**，再在 Windows 上用
> **Sideloadly** 以你的免费 Apple ID 签名并安装。免费账号签的 App **7 天过期**，到期重装。
>
> **已验证（2026-12-09）**：仓库 `QinGang746/mysql-app-aoMen` 的 Run #4 构建成功，
> 产物为 arm64、`MinimumOSVersion 16.0`、已放行 HTTP（ATS），
> 本地副本：`mysql-aoMen6HeCai\2.4-App-安装包\ios\App-unsigned-*.ipa`。

---

## 1. 整体流程

```text
Windows 推送代码到 GitHub
        │
        ▼
GitHub Actions（macOS runner）
  安装依赖 → npx cap add ios → cap sync ios
  → 给 Info.plist 加 HTTP 放行 → xcodebuild（不签名）
  → 打包成 App-unsigned.ipa → 上传 Artifact
        │
        ▼
Windows 下载 App-unsigned.ipa
        │
        ▼
Sideloadly（免费 Apple ID 签名）
        │
        ▼
iPhone 13 安装 → 信任证书 → 7 天后重签
```

工作流文件：`mysql-aoMen6HeCai-product-app\.github\workflows\build-ios-unsigned.yml`

---

## 2. 前置条件

| 项 | 说明 |
|---|---|
| GitHub 账号 | 工作流跑在 GitHub Actions 上；私有仓库也可以 |
| Node.js 版本 | 工作流固定用 Node 24（Capacitor 9 CLI 要求 ≥ 24，Node 22 会报 fatal）；本机不需要 |
| 把 App 工程推到仓库 | Actions 的代码来源必须是 Git 仓库 |
| Windows 电脑 | 安装 iTunes（Apple 官网版）或「Apple 设备」App（提供 iPhone 驱动） |
| Sideloadly | Windows 侧签名/安装工具，官网免费下载 |
| 免费 Apple ID | 首次签名时登录；不要用主账号更安全，建议单独注册一个 |
| iPhone 13 | iOS 16+ 需要在设置里打开「开发者模式」；连接电脑并信任 |

### 2.1 把 App 工程推到 GitHub

```powershell
cd E:\qgTest_ClaudeCode\mysql-aoMen6HeCai-product-app
git init
git add .
git commit -m "init Capacitor app project"
git branch -M main
git remote add origin https://github.com/<你的账号>/<仓库名>.git
git push -u origin main
```

`.gitignore` 已排除 `node_modules/`、`android/app/build/`、签名文件等，推送体积不大。
`ios/` 目录不需要提前生成，工作流会在 macOS 上自动生成。

> 私有仓库也支持 Actions。免费额度按 macOS 10 倍计费（2000 分钟/月 ≈ 200 分钟 macOS），
> 单次构建约 8~15 分钟，够用；公开仓库不消耗额度。

---

## 3. 触发构建并下载 IPA

1. 打开 GitHub 仓库 → **Actions** → 左侧 **Build unsigned iOS IPA**；
2. 点 **Run workflow** → 选 `main` → Run；
3. 等任务变绿（首次会下载 CocoaPods/依赖，可能 10~20 分钟）；
4. 进入这次运行，页面底部 **Artifacts** 下载 `App-unsigned-ipa.zip`；
5. 解压得到 `App-unsigned.ipa`。

产物是**未签名**的，不能直接双击安装，必须经过下一步签名。

---

## 4. Windows 上用 Sideloadly 安装（详细步骤）

> 前提：本机已有 `App-unsigned-*.ipa`（仓库已构建，并已下载到
> `mysql-aoMen6HeCai\2.4-App-安装包\ios\`）。这是**未签名**包，必须用 Sideloadly 签名后才能安装。

### 4.1 一次性准备（Windows + iPhone）

> 也可以先运行 `scripts-app\03-setup-env检查并安装环境.bat`：它会检查 iTunes/Apple 设备与 Sideloadly，
> 并按配置下载安装（安装过程仍需你在向导里点下一步）。

1. **安装 iPhone 连接工具**（二选一，不要同时装）：
   - 从 **apple.com** 下载安装 **iTunes 64 位桌面版**（不要用 Microsoft Store 版，Sideloadly 识别更稳）；
   - 或安装微软商店的「Apple 设备」App。
   打开一次，用数据线连接 iPhone。
2. **安装 Sideloadly**：打开 https://sideloadly.io → 下载 Windows 版 → 安装。
3. **iPhone 设置**：
   - 用**能传数据的数据线**连接电脑（不是纯充电线）；
   - 手机弹窗点「信任此电脑」，输入锁屏密码；
   - 安装过程中保持手机解锁。
4. **打开开发者模式（iOS 16+）**：
   - 设置 → 隐私与安全性 → **开发者模式** → 打开 → 重启手机；
   - 如果找不到这个菜单：先按 4.3 装一次，Sideloadly 报「Developer Mode disabled」后菜单会出现，
     再打开、重启、重新点 Start。
5. **准备 Apple ID**：免费账号即可（建议单独注册一个）；开启双重认证，准备好 6 位验证码。

### 4.2 确认电脑能识别 iPhone

- 打开 iTunes / Apple 设备，能看到你的 iPhone；
- 或 Sideloadly 顶部能看到设备名称/UDID。
- 看不到时：换 USB 口/数据线，重新「信任」，重装 Apple Mobile Device 驱动。

### 4.3 签名并安装

1. 打开 Sideloadly；
2. IPA 一栏选择：
   `E:\qgTest_ClaudeCode\mysql-aoMen6HeCai\2.4-App-安装包\ios\App-unsigned-20261209-170350.ipa`
   （也可以把 IPA 直接拖进窗口）；
3. 顶部确认设备是你的 iPhone 13；
4. **Apple ID** 填免费账号；
5. （可选）Advanced Options：
   - 若提示 Bundle ID 已存在，可把 `com.aomen6hecai.dashboard` 改成 `com.aomen6hecai.dashboard1` 再装；
   - 其他选项保持默认；
6. 点 **Start**；
7. 弹窗输入 Apple ID 密码；有双重认证时输入 6 位验证码；
8. 等待出现 **Done / Installation complete**（约 1~3 分钟）；
9. 手机：设置 → 通用 → **VPN 与设备管理** → 点你的 Apple ID → **信任**；
10. 回桌面打开「数据看板」。

> 首次打开若提示「未受信任的开发者」，重复第 9 步。
> App 需要能访问 `http://47.109.81.202:3000`，否则会白屏。

### 4.4 常见报错

| 报错/现象 | 原因 | 处理 |
|---|---|---|
| Unable to Verify App / 未受信任 | 证书未信任 | 设置 → 通用 → VPN 与设备管理 → 信任 |
| Developer Mode disabled | 开发者模式未开 | 按 4.1 第 4 步打开并重启 |
| Please sign in with an app-specific password | 2FA 登录被拒 | 在 appleid.apple.com 生成「App 专用密码」代替密码 |
| maximum number of apps reached | 免费账号每设备最多 3 个 | 删掉不用的自签 App，或等 7 天 |
| device not detected | 驱动/数据线/信任问题 | 换线换口，重装 iTunes/Apple 设备，重新信任 |
| Anisette data not found | 缺少 Apple 组件 | 安装 iCloud for Windows 或「Apple 设备」App 后重试 |
| App 打不开（7 天后） | 免费证书过期 | 用 Sideloadly 重新签装 |
| 白屏 | 手机访问不到服务器 | 手机浏览器先打开 `http://47.109.81.202:3000` 验证网络 |

> Sideloadly 会为你的设备申请免费开发证书，不需要付费开发者账号。
> 如果第一次登录失败，先在 appleid.apple.com 生成「App 专用密码」再用。

---

## 5. 7 天限制与续签

免费 Apple ID 的限制（苹果规则，无法绕过）：

- 签名 **7 天**后 App 打不开，需要重新签名安装；
- 每个设备最多 **3 个**免费签名的 App；
- 每周最多申请 **10 个** App ID。

续签方式：

- **Sideloadly**：到期前重新拖入同一个 IPA、再 Start 一次即可；
- **AltStore + AltServer**（可选）：Windows 常驻 AltServer，手机与电脑同一 Wi-Fi 时可自动续签，
  适合长期使用；初次安装仍需要 AltServer。

---

## 6. 常见问题

**Q：App 打开是白屏？**
A：工作流已给 `Info.plist` 加 `NSAllowsArbitraryLoads`，正常能加载 `http://47.109.81.202:3000`。
仍白屏时检查：手机能否访问该 IP:3000、服务器是否在运行、构建日志里 ATS 配置是否打印成功。

**Q：提示「无法安装」或「未受信任的开发者」？**
A：先在「VPN 与设备管理」里信任证书；确认 iOS 开发者模式已开；免费账号限制（3 个 App/7 天）是否超了。

**Q：Actions 构建失败在 `npx cap add ios` / CocoaPods？**
A：看日志。工作流会自动 `brew install cocoapods`；若 Capacitor 9 需要更新的 Xcode，
把 `runs-on: macos-latest` 改成当时最新的 `macos-XX` 镜像，或在日志里确认 Xcode 版本。

**Q：能不能直接让别人也装？**
A：免费账号签的 App 只对签名时绑定的设备有效，且 7 天过期。要给多台手机/长期使用，
需要 Apple Developer Program（$99/年）走 TestFlight 或 ad-hoc。

**Q：以后换了服务器地址？**
A：改 `capacitor.config.js` 的 `server.url`，重新触发云构建并重装；页面内容本身由服务器提供，
只改网页不需要重打 App。

---

## 7. 安全与后续

- 不要把 Apple ID 密码写进仓库或脚本；Sideloadly 只在本机使用。
- 当前服务器是 HTTP，App 内放行了明文请求；建议尽快换 HTTPS 域名，然后删掉工作流里的
  ATS 例外步骤，iOS 更安全，也能正常使用 PWA。
- 这个 App 是远程 WebView 壳：没有网络时打不开；上架 App Store 也可能因「功能过于简单」被拒，
  内部使用/TestFlight 没问题。

---

## 8. 可选：不想用 GitHub Actions

Codemagic、Bitrise 等也有 macOS 云构建，思路相同：生成 IPA 时不签名（`CODE_SIGNING_ALLOWED=NO`），
下载后用 Sideloadly 签名。它们的免费额度/配置方式不同，但都需要把工程放到 Git 仓库。
