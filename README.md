# ZCode Remote for iOS

把 ZCode 官方的 Web 远程控制页面（`https://zcode.z.ai/remote/v4`）内嵌进一个原生 iOS 外壳，
用手机控制电脑上的 ZCode。

## 为什么内嵌 H5 而不是原生重写

远控页面的三样核心能力都不适合在原生层复刻：

| 能力 | 页面里的做法 | 原生重写的代价 |
| --- | --- | --- |
| 登录 | `location.assign` 跳到 chat.z.ai 做 OAuth，回调到 `/remote/v4` | 要自己接 OAuth，拿账号 JWT |
| 配对 | 中继 WebSocket `wss://zcode.z.ai/api/v1/remote/ws2`，`auth_init` → `pair_status_ack: matched` | 协议一变就得跟着改 |
| 收发 | 中继上跑 RPC 分帧 | 同上 |

内嵌之后这些全部沿用页面现有逻辑，官方升级页面即自动获得新能力；原生层只做手机端该做的事。

## 功能

- **内嵌官方远控页面**，登录态、已配对设备持久保存（`WKWebsiteDataStore.default()`）
- **扫码连接电脑**：对着桌面端 ZCode「远程控制」里的二维码扫一下即可；不方便用摄像头对准时，
  可以从相册里选一张带二维码的截图（Vision 在设备上识别，不上传），也支持手动粘贴链接
- **记住上次的设备**，冷启动直达；菜单里可回到设备列表换一台电脑
- **全屏模式**（菜单里开启）：隐藏原生工具栏，右侧边缘只留一个淡色悬浮按钮，
  点开有刷新 / 返回 / 扫码 / 设置，把屏幕尽量让给工作区
- **主题跟随页面**：读取页面的 `zcode-theme`，原生工具栏 / 设置页同步深浅色，启动首帧不闪白
- **文件下载**：网页下载的文件走系统分享面板（存储到“文件” / AirDrop）
- **外链分流**：在远控页面里点开的文档、社区等链接用应用内浏览器打开，点“完成”即回，
  App 不退后台、远控连接不断；登录链路上的跨域跳转留在应用内，否则登录态拿不回来。
  页面内整页跳到别处（分享页等）时，工具栏出现返回键，左边缘右滑也可返回
- **JS 对话框**：`alert / confirm / prompt` 转成原生弹窗（WKWebView 默认不弹）
- 断网横幅、首屏加载失败整页重试、Toast
- **应用锁**：退后台再回来需要 Face ID / Touch ID / 密码（可选，默认关）
- 屏幕常亮（可选）
- 深链：`zcode-remote://open?url=<encoded 远控链接>`

## 目录结构

```
project.yml                  # XcodeGen 配置（Info.plist 由它生成到 Config/，已 gitignore）
App/Sources/
  ZCodeRemoteApp.swift       # 入口
  App/                       # 组装根、根视图、默认设备链接
  Web/                       # WKWebView 状态模型、导航/弹窗/下载代理
  Features/                  # 工具栏与全屏悬浮控件、扫码（含相册导入）、设置、诊断、应用锁、错误页
  Platform/                  # 偏好、网络监听、应用锁
  Support/                   # 双语、震感、分享面板、原生弹窗、应用内浏览器
  Resources/                 # Assets.xcassets（图标、强调色、启动底色）
Packages/ZCodeRemoteCore/    # 纯逻辑：远控链接解析 + 导航分类（含单元测试）
Scripts/make-icon.js         # 生成图标（零依赖，node Scripts/make-icon.js）
.github/workflows/ci.yml     # 云构建
```

## 构建与安装

要求 iOS 16+。

### 方式 A：Mac 本地构建（推荐，可直接真机安装）

```bash
brew install xcodegen        # 只需一次
xcodegen generate            # 生成 ZCodeRemote.xcodeproj 与 Config/ZCodeRemote-Info.plist
open ZCodeRemote.xcodeproj
```

1. 选中 `ZCodeRemote` target → Signing & Capabilities → 选择你的 **Personal Team**（免费 Apple ID 即可）。
   `project.yml` 里 `DEVELOPMENT_TEAM` 沿用了 TypeFree-iOS 的团队，换机器的话改成自己的。
2. 数据线连上 iPhone，Cmd+R。

### 方式 B：GitHub Actions 云构建（无 Mac 也能持续验证）

推到 GitHub 后自动触发（`push` 到 main/master、`pull_request`，或手动 `workflow_dispatch`）：

1. `swift test` 跑核心包的单元测试；
2. `xcodegen generate` 后分别做模拟器构建和真机（未签名）构建；
3. 打包出未签名 IPA，上传为 artifact `ZCodeRemote-device-ipa`。

未签名 IPA 可用 Sideloadly / AltStore / 爱思助手等工具重签安装。

```bash
git init && git add -A && git commit -m "init"
gh repo create zcode-remote-ios --private --source=. --push
```

## 首次使用

1. 首次启动会打开 `DefaultRemote.swift` 里写死的设备链接（当前是 `DESKTOP-GA39INA` 那一台），
   换电脑的话改成你自己的二维码链接，或直接点右上角扫码。
2. 页面会要求登录，**选和电脑端相同的登录平台**，用同一个账号。登录页有三个入口：
   Z.ai（全球）、Z.ai（中国）、BigModel（中国）。智谱 Coding Plan 的账号选「连接 BigModel 继续使用」；
   选错平台会提示设备不属于当前账号。中继会校验设备归属，这不是 App 能绕开的。
3. 登录后即进入该电脑的工作区。

## 登录是怎么走的

登录由页面自己完成，原生层不参与，只保证这条路全程留在应用内：

1. 打开远控页面，没有登录态时显示页面自带的登录页。
2. 页面用 `location.assign` 跳到 `chat.z.ai/api/oauth/authorize`，再重定向到 `chat.z.ai/auth`。
3. 在 `chat.z.ai/auth` 完成登录。手机验证码、密码、邮箱、两步验证、微信都是它自己的接口请求，
   没有跳到第三方域名，也没有弹窗。
4. 跳回 `zcode.z.ai/remote/v4?code=…&state=…`，页面校验 state、写入会话，回到原来的设备链接。
5. 页面用会话换中继令牌，连上中继并发送 `auth_init` 配对。

两端必须登录同一个 Z.ai 账号，中继会校验设备归属。桌面端二维码只是一条带 `sid` 的远控链接，
不带任何凭证，所以“扫码”是选电脑，不是登录。

以上是从远控页面和登录页（`prod-fe-1.2.110`）的代码里读出来的，没有在真机上验证过；
Z.ai 改版后如有出入，以实际表现为准。

## 和第三方 App「Zcode Mobile」的区别

App Store 上的 [Zcode Mobile](https://apps.apple.com/tr/app/zcode-mobile/id6801154272) 是个人开发者的作品，
同样是网页外壳，但它连的是桌面端的**局域网**服务，页面来源是 `http://192.168.x.x:端口`。它登不上，原因就在这里：

OAuth 的回调地址在页面代码里是写死的 `https://zcode.z.ai/remote/v4`。从局域网页面发起登录，
授权完会被送回官方域名，而登录前保存的防伪 state 存在局域网来源的本地存储里——官方域名这边找不到它，
页面只能报“登录失败，授权流程未完成”。

本 App 加载的就是官方域名下的页面，state 的存取在同一个来源，结构上没有这个问题。代价是必须联网，
不能像它那样在局域网内直连。

## 注意事项

- **后台挂起**：iOS 会在退后台几秒后挂起 App，WebSocket 随之断开；回到前台页面会自己重连
  （页面有 `visibilitychange` 处理）。如果回来看见“正在重连”，等一两秒即可。
- **二维码会失效**：桌面端重新生成二维码后，旧链接会提示“链接已失效”，在 App 里重新扫一次。
- **键盘**：交给 WKWebView 自己处理，和 Safari 一致（布局视口不变，把聚焦的输入框滚到键盘上方）；
  SwiftUI 这边对内容区 `ignoresSafeArea(.keyboard)`。页面是按手机 Safari 的行为开发的，这样最不容易出偏差。
  真机上如果输入框仍被键盘遮住，请反馈——这块没法在 Windows 上验证。
- **应用锁**走的是 `deviceOwnerAuthentication`（生物识别失败自动回退到密码），不会把人锁死；
  设备没设密码时该开关不可用。
- **先 `window.open()` 再赋值 `location` 的链接不会打开**（bundle 里终端输出中的链接是这种写法）。
  这类请求的首个地址是 `about:blank`，载入主视图会让应用白屏，所以一律忽略。真机遇到再说。
- **离开当前页面的判定**只看一件事：在应用页面里、用户主动点开的、不属于应用本体的链接。
  正停在登录授权页时任何跳转都留在应用内——防止 Z.ai 哪天把登录按钮改成普通链接后登录被打断。

## 开发说明

本项目是在 Windows 上写的，**本机没有 Swift 工具链，代码没有经过本地编译**。
推送后的第一次 CI 运行才是第一次真正的编译；如果 Actions 里有 `error:`，
把它贴回来即可继续修。

提交前在本地做过的检查：

| 检查 | 做了什么 |
| --- | --- |
| 语法解析 | 用 tree-sitter 的 Swift 语法解析全部 `.swift` 文件，无语法错误 |
| 代理方法签名 | 对照 Apple 官方文档，逐个核对 `WKNavigationDelegate` / `WKUIDelegate` / `WKDownloadDelegate` / `AVCaptureMetadataOutputObjectsDelegate` 的方法签名。签名写错不会报编译错，方法只会永远不被调用 |
| 链接解析逻辑 | `Packages/ZCodeRemoteCore` 带单元测试，CI 会先跑 |
| 工程配置 | `project.yml` / `ci.yml` 结构校验，Assets 的 JSON 解析 |

类型检查和链接只能靠 CI。

踩过的一个坑：`PhotosPicker` / `PhotosPickerItem` 这套 SwiftUI 风格的 API 放在 SDK 的交叉导入 overlay 里
（`PhotosUI.swiftcrossimport`），**同一个文件**必须同时 `import PhotosUI` 和 `import SwiftUI` 才可见。
只 import 其中一个会报 `cannot find type 'PhotosPickerItem' in scope`，而文档上只写着它属于 PhotosUI。

```bash
node Scripts/make-icon.js     # 重新生成图标
```
