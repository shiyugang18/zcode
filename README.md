<div align="center">

<img src="App/Sources/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="112" height="112" alt="Zcode Mobile Icon" />

# Zcode Mobile

**面向桌面端 ZCode 工作区的开源 iOS 客户端**
*An open-source iOS client for the ZCode desktop workspace.*

<p>
  <img src="https://img.shields.io/badge/Platform-iOS%2016.0%2B-0A84FF?style=flat-square&logo=apple&logoColor=white" alt="iOS 16.0+" />
  <img src="https://img.shields.io/badge/Swift-5%20%7C%20SwiftUI-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 5 | SwiftUI" />
  <img src="https://img.shields.io/badge/Device-iPhone%20%26%20iPad-34C759?style=flat-square" alt="iPhone & iPad" />
  <a href="https://github.com/shiyugang18/zcode/actions/workflows/ci.yml">
    <img src="https://github.com/shiyugang18/zcode/actions/workflows/ci.yml/badge.svg" alt="iOS CI" />
  </a>
  <a href="https://github.com/shiyugang18/zcode/releases">
    <img src="https://img.shields.io/github/v/release/shiyugang18/zcode?include_prereleases&label=Release&color=blue&style=flat-square" alt="GitHub Release" />
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-blue?style=flat-square" alt="MIT License" />
  </a>
</p>

<p>
  <a href="#-界面预览">界面预览</a> ·
  <a href="#-核心特性">核心特性</a> ·
  <a href="#-快速开始">快速开始</a> ·
  <a href="#-构建与安装">构建与安装</a> ·
  <a href="#-架构与目录">架构与目录</a> ·
  <a href="#-常见问题">常见问题</a>
</p>

</div>

> [!NOTE]
> **Zcode Mobile** 是独立开发的开源第三方移动客户端，需配合桌面端 **ZCode** 的「远程控制」功能使用，并非 ZCode / Z.ai 官方产品。

---

## 📱 界面预览

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/home-connect.jpg" width="240" alt="工作区连接首页" />
      <br />
      <sub><b>工作区连接首页</b><br />扫码连接、相册导入与已配对设备快捷进入</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/workspace-fullscreen.png" width="240" alt="全屏工作区" />
      <br />
      <sub><b>全屏工作区</b><br />隐藏顶部栏的沉浸式视图与右侧可拖动悬浮 <code>+</code></sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/floating-menu.png" width="240" alt="悬浮快捷菜单" />
      <br />
      <sub><b>悬浮快捷菜单</b><br />一键切换会话列表、扫码、刷新、设置或断开</sub>
    </td>
  </tr>
</table>

---

## ✨ 核心特性

### 沉浸式移动端工作区
- **全屏工作区 + 可拖动悬浮控制**：连接后默认隐藏顶部工具栏，把整块屏幕留给任务与代码输出；屏幕边缘提供半透明磨砂 **`+`** 悬浮按钮，支持全屏自由拖动、松手自动吸附到左/右边缘并记忆位置，轻点即可展开「会话列表 / 扫码连接 / 刷新 / 连接设置 / 断开连接」菜单。
- **精致深色视觉与中英双语**：深曜石环境光画布、青蓝渐变主操作区、居中磨砂「连接设置」浮层，支持在首页通过 `Language / 语言` 实时切换简体中文、English 或跟随系统。
- **iPhone & iPad 自适应**：针对紧凑屏与宽屏均做了布局适配。

### 便捷配对与快捷重连
- **三种连接方式**：
  - **相机扫码**：全屏通透取景框与动态青光扫描线，对准桌面端 ZCode 二维码秒连。
  - **相册导入**：直接选择带二维码的截图，基于 Apple `Vision` 框架在设备本地离线识别，不上传任何图片。
  - **手动连接**：在「连接设置」浮层中一键粘贴或编辑远控链接。
- **快捷重连与刷新保护**：
  - 自动记住已配对设备，冷启动直达上次工作区；主动断开后仍会在首页保留 **「快捷进入」** 卡片，下次轻点即可重连。
  - 针对官方 Web 页面加载后通过 `history.replaceState` 清除 URL 参数的行为做了保护：原生层独立保存完整设备链接，点击刷新时自动以完整参数重载，避免误触发「连接参数缺失」报错。

### 原生体验与安全隐私
- **完整登录链路**：直接加载官方远控域名（`https://zcode.z.ai/remote/v4`），使用持久化 `WKWebsiteDataStore`，OAuth 授权与中继配对全部在应用内完成，不丢失 `state` 与登录态。
- **智能外链与下载**：页面内打开的文档/社区外链通过应用内 `SFSafariViewController` 浏览，不切后台、不断连；文件下载完成后自动拉起系统分享面板（存储到“文件” / AirDrop）。
- **实用增强**：支持 Face ID / Touch ID / 密码应用锁、屏幕常亮（盯长任务不自动息屏）、断网横幅、深链唤起（`zcode-remote://open?url=...`）以及脱敏的本地诊断日志。

---

## 🚀 快速开始

1. 在电脑上打开桌面端 **ZCode**，进入 **「远程控制 / Remote Control」** 生成连接二维码。
2. 在手机上打开 **Zcode Mobile**：
   - 点击 **「扫描二维码连接」** 对准屏幕扫码；或
   - 点击 **「相册导入」** 选择已保存的二维码截图；或
   - 点击左下角设置按钮在 **「连接设置」** 中粘贴远控链接。
3. 首次使用会跳转到官方登录页，请**选择与桌面端相同的登录平台和账号**（Z.ai 全球 / Z.ai 中国 / BigModel 中国）。
4. 连接成功后即可进入全屏工作区；下次打开 App 自动恢复连接，或通过首页 **「快捷进入」** 卡片一键直达。

---

## 🛠️ 构建与安装

环境要求：**iOS 16.0+**，**Xcode 15+**。

### 方式一：Mac 本地构建（推荐）

```bash
# 1. 安装 XcodeGen（只需一次）
brew install xcodegen

# 2. 生成 Xcode 工程与 Info.plist
xcodegen generate

# 3. 打开工程
open ZCodeMobileApp.xcodeproj
```

1. 在 Xcode 中选中 `ZCodeMobileApp` target → **Signing & Capabilities**，将 **Team** 改为你自己的 Apple Developer 团队（免费个人 Apple ID 即可）。
2. 如需自定义包名，可修改 [project.yml](project.yml) 中的 `PRODUCT_BUNDLE_IDENTIFIER`（当前为 `com.zcode.mobile.ios`）后重新执行 `xcodegen generate`。
3. 连接 iPhone，按 `⌘R` 运行安装。

### 方式二：直接下载 GitHub Releases 产物（无需 Mac）

前往 [GitHub Releases](https://github.com/shiyugang18/zcode/releases) 下载对应版本产物：

| 产物文件 | 说明 |
| --- | --- |
| `ZCodeMobileApp-vX.Y.Z-unsigned.ipa` | Release 配置编译的真机未签名安装包，可使用 **AltStore / SideStore / Sideloadly / 爱思助手** 重签安装（支持 TrollStore 的设备可直接安装） |
| `ZCodeMobileApp-vX.Y.Z-iOS-Simulator.app.zip` | Release 配置编译的 iOS 模拟器应用包，解压后可直接拖入 Xcode Simulator 体验 |
| `ZCodeMobileApp-vX.Y.Z-dSYMs.zip` | Release 调试符号表，用于崩溃日志符号化分析 |
| `SHA256SUMS.txt` | 全部产物的 SHA-256 校验和 |

### 方式三：GitHub Actions CI 与自动发版

- **日常 CI**（[.github/workflows/ci.yml](.github/workflows/ci.yml)）：在 `push`、`pull_request` 或手动触发时自动运行：
  1. 执行 `ZCodeRemoteCore` 核心包单元测试；
  2. 通过共享 Action 安装 XcodeGen 并生成工程；
  3. 验证 iOS Simulator（Debug）构建与 iOS 真机未签名 Release 构建；
  4. 调用 [Scripts/package-ipa.sh](Scripts/package-ipa.sh) 打包并校验 `arm64` 架构与 `Info.plist`，上传 **`ZCodeMobileApp-device-ipa`**（含 `SHA256SUMS.txt`）与 **`ZCodeMobileApp-simulator-build`** 产物。
- **正式发版**（[.github/workflows/release.yml](.github/workflows/release.yml)）：推送 `v*` 语义化标签（如 `v1.0.0`、`v1.1.0-beta.1`）或在 Actions 页面手动运行 **Release iOS**，会自动注入版本号与递增 Build 号、跑完测试、构建全套 Release 产物并发布到 GitHub Releases：

```bash
git tag v1.0.0
git push origin v1.0.0
```

### 重新生成 App 图标

图标脚本零第三方依赖（Node.js 内置模块 + 3× 超采样抗锯齿 + SDF 矢量徽标渲染）：

```bash
node Scripts/make-icon.js
```

---

## 🏗️ 架构与目录

### 为什么采用「原生外壳 + 官方 Web 远控」？

| 能力 | 官方页面实现 | 本项目策略 |
| --- | --- | --- |
| 账号登录 | 跳转 `chat.z.ai` 完成 OAuth 并回调 `/remote/v4` | 原生 `WKWebView` 保留跨域登录链路，同源存取 `state` 与登录态 |
| 设备配对与通信 | 中继 WebSocket + RPC 分帧 | 直接复用官方页面，桌面端与服务端升级后自动获得新能力 |
| 移动端体验 | 扫码、相册识别、全屏悬浮交互、应用锁、常亮、下载分享 | 全部由 SwiftUI / UIKit 原生实现 |

### 目录结构

```text
.
├── project.yml                         # XcodeGen 工程定义（生成 .xcodeproj 与 Info.plist）
├── App/Sources/
│   ├── ZCodeMobileApp.swift            # SwiftUI 应用入口与深链分发
│   ├── App/
│   │   ├── AppModel.swift              # 长生命周期对象组装根
│   │   ├── RootView.swift              # 未连接首页 / 全屏工作区 / 浮层路由
│   │   └── DefaultRemote.swift         # URL Scheme 定义
│   ├── Features/
│   │   ├── WorkspaceConnectView.swift  # 工作区连接首页（侧边栏、快捷进入、底部停靠栏）
│   │   ├── ConnectionSettingsModal.swift # 居中磨砂「连接设置」浮层卡片
│   │   ├── FloatingControls.swift      # 全屏可拖动 + 自动贴边悬浮「+」菜单
│   │   ├── MainToolbar.swift           # 可选顶部固定工具栏
│   │   ├── Scanner/                    # 全屏通透扫码页与 AVCapture 控制器
│   │   ├── SettingsSheet.swift         # 语言、安全、显示、诊断与清除数据
│   │   ├── LockScreenView.swift        # 生物识别/密码应用锁页面
│   │   ├── FailureView.swift           # 首屏网络错误重试页
│   │   └── DiagnosticsView.swift       # 本地脱敏诊断日志
│   ├── Web/
│   │   ├── RemoteWebModel.swift        # WKWebView 状态桥、参数保护刷新、主题同步
│   │   ├── RemoteWebView.swift         # WKWebView SwiftUI 封装
│   │   └── WebNavigationDelegate.swift # 导航分流、JS 弹窗转原生、文件下载
│   ├── Platform/                       # 偏好与历史连接、网络监听、应用锁控制器
│   ├── Support/                        # 主题规范、双语、Vision 二维码解析、震感、Safari/分享
│   └── Resources/Assets.xcassets/      # AppIcon、AccentColor、LaunchBackground
├── Packages/ZCodeRemoteCore/           # 纯 Swift 核心包：链接解析、导航决策、主题映射 + 单元测试
├── Scripts/
│   ├── make-icon.js                    # 零依赖 1024×1024 AppIcon 生成脚本
│   └── package-ipa.sh                  # 未签名 IPA 打包、架构与 Info.plist 校验脚本
├── docs/screenshots/                   # README 界面预览截图
└── .github/
    ├── actions/setup-xcodegen/         # 共享 XcodeGen 安装 Composite Action
    ├── release.yml                     # GitHub Release 自动变更日志分类配置
    └── workflows/
        ├── ci.yml                      # GitHub Actions 自动化测试与 Release IPA 构建
        └── release.yml                 # Tag / 手动触发的 GitHub Releases 自动发版流程
```

### 运行单元测试

核心纯逻辑独立封装在 `Packages/ZCodeRemoteCore` 中，不依赖 UIKit / WebKit，可在命令行直接运行：

```bash
swift test --package-path Packages/ZCodeRemoteCore
```

---

## ❓ 常见问题

<details>
<summary><b>1. 登录后提示「设备不属于当前账号」怎么办？</b></summary>

手机端与电脑端必须登录**同一个平台与同一个账号**。官方登录页包含 Z.ai（全球）、Z.ai（中国）、BigModel（中国）三个入口，例如智谱 Coding Plan 账号需选择「BigModel」入口登录。若选错平台，可在悬浮菜单 → 连接设置 → 应用偏好与诊断 →「退出登录并清除网站数据」后重新登录。
</details>

<details>
<summary><b>2. 切到后台几秒后再回来显示「正在重连」正常吗？</b></summary>

正常。iOS 会在应用进入后台后挂起网络连接，WebSocket 会随之断开；回到前台后页面会通过 `visibilitychange` 自动重连，通常等待 1～2 秒即可恢复。
</details>

<details>
<summary><b>3. 提示「手机连接已失效」怎么办？</b></summary>

当电脑端重新生成了远程控制二维码时，旧二维码中的 `sid` 会在服务端失效。点击右侧悬浮 **`+`** 菜单中的 **「扫码连接」** 重新扫一次桌面端新二维码即可，同设备的「快捷进入」记录也会自动更新。
</details>

<details>
<summary><b>4. 隐私与数据安全如何保障？</b></summary>

- 本应用没有任何自有后端服务器，不收集或上传任何聊天记录、账号信息与设备标识。
- 相册二维码识别完全基于 iOS 本地 `Vision` 框架离线完成。
- 诊断日志仅保存在内存里，且会自动脱敏所有 URL 参数值（不记录 `sid`、`code`、`state` 等敏感内容）。
</details>

<details>
<summary><b>5. 没有 Mac，怎么安装 Releases 里的未签名 IPA？</b></summary>

未签名 IPA 不能直接点开安装，需要用**你自己的 Apple ID（免费账号即可）重签**：

- **Sideloadly**（[sideloadly.io](https://sideloadly.io)，Windows / macOS）：手机用数据线连上电脑，把 IPA 拖进窗口，输入 Apple ID 后点 **Start**。Windows 上请先从苹果官网安装 iTunes 与 iCloud（不要用微软商店版），否则会连接失败。
- **AltStore**（[altstore.io](https://altstore.io)）：先把 AltStore 装到手机上，点 **My Apps → +** 选择 IPA；电脑上运行着 AltServer 时，会在同一 Wi-Fi 下自动续签。SideStore 的操作类似，但不需要常驻电脑。
- **TrollStore**：仅支持部分旧系统（iOS 14.0 – 17.0），安装后无需签名、不会过期。

用免费 Apple ID 签出的应用 **7 天到期**，到期后用同一个 Apple ID 重新签名即可，应用数据会保留；同一台设备最多同时侧载 3 个应用。安装后首次打开若提示「不受信任的开发者」，到 **设置 → 通用 → VPN 与设备管理** 里信任该证书即可。
</details>

---

## 🤝 参与贡献

欢迎提交 Issue 或 Pull Request 一起改进体验！

1. Fork 本仓库并创建你的功能分支（`git checkout -b feat/your-feature`）
2. 修改代码并确保核心测试通过（`swift test --package-path Packages/ZCodeRemoteCore`）
3. 提交更改并发起 Pull Request

## ⚠️ 免责声明

本项目为社区开源的第三方客户端，仅作为 ZCode 官方 Web 远程控制页面的移动端原生封装，与 ZCode / Z.ai 官方无隶属关系。请仅在可信设备与可信网络环境下使用。

## 📄 开源协议

本项目基于 [MIT License](LICENSE) 开源。
