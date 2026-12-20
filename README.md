# VNCGrid

macOS 上的批量 VNC 监控工具：一次导入多台主机的 IP，自动建立多个 VNC 连接，并**依据当前监控窗口数量自动排列窗口**（网格 / 横排 / 竖排 / 层叠）。

原生 AppKit + Swift，RFB 3.8 协议栈自主实现，无第三方依赖。

> **重要说明**：本项目是原生 **macOS** 应用，不是 iOS 应用。iOS/iPadOS 的沙盒机制不允许第三方 App 自由创建和排列多个系统窗口，"按监控窗口数量排列窗口"只有 macOS（NSWindow）才能原生实现。如果你确实需要 iOS 端，请改为"App 内监控墙网格"（UICollectionView 平铺多个画面）的方案。

---

## 功能

- **批量导入主机 + 账号密码绑定**：从 `.txt` / `.csv` 导入，每行一个，支持
  - `192.168.1.10` （默认端口 5900）
  - `192.168.1.10:5900`
  - `192.168.1.10:5900, admin, pass123` （IP:端口, 账号, 密码）
  - `192.168.1.10:5900, admin, pass123, 机房A` （+ 名称）
  - `192.168.1.10, 5900, admin, pass123, 机房A` （端口独立成列）
  - 自动按 `host:port` 去重、跳过注释行（`#`）；留空的密码自动套用界面上的"默认 VNC 密码"
- **批量连接**：一键连接全部启用的主机，每台一个独立窗口
- **多桌面配置**（新增）：把一组指定 IP 保存为一个"桌面"，每个桌面可绑定
  - 自己的账号密码、排列方式、间距、宽高比
  - `打开此桌面`：批量连接该组 IP 并按该桌面的配置排列窗口
  - `关闭此桌面`：只关闭该桌面的全部 VNC 窗口
  - `关闭当前桌面`：关闭当前活动桌面的全部窗口
  - `关闭所有窗口`：一键关闭全部 VNC 窗口（含手动连接的）
  - 桌面配置持久化到 `~/Library/Application Support/VNCGrid/desks.json`
- **自动窗口排列**（核心）：连接数变化时自动重排
  - 自动网格：根据窗口数量与屏幕宽高比，计算最接近目标比例的行列数
  - 水平平铺 / 垂直平铺 / 层叠
  - 可配置间距与目标宽高比；不满一行时居中
- **远程控制**：鼠标左/右键、拖动、滚轮；键盘按键与修饰键（已内置常用键码 → X11 keysym 映射）
- **剪贴板同步**：接收服务器 `ServerCutText`
- **状态显示**：主面板实时显示每台主机是否已连接、账号、所属桌面窗口数
- **本地持久化**：主机、偏好、桌面配置保存在 `~/Library/Application Support/VNCGrid/`

### 关于"多桌面"与 macOS Spaces（真实桌面投放）

AppKit 公开 API **无法把已存在的窗口投放到指定的第 N 个虚拟桌面**（没有 Space ID API）。本工具采用可行路径实现真实投放：

- **先切换、再创建**：每个桌面可设置"目标桌面 1-9"。打开桌面时先通过 AppleScript（`System Events`）发出 `Ctrl+数字` 切到目标 Space，再批量创建 VNC 窗口——窗口会落在创建时所在的桌面，从而实现"指定 IP 组在指定桌面打开并排列"。
- **一次性授权**：发送系统按键需"辅助功能"权限。首次点主界面 **"授权桌面控制"**，在弹出的系统设置中勾选本 App（或允许）。本工具是独立 AppKit 应用、非沙盒，不需要 macos-native-bridge 的桥接应用。
- **未授权时降级**：不填目标桌面，或系统未授权时，窗口仍在当前桌面正常创建与排列，不影响其他功能。
- **目标桌面序号**：macOS 默认快捷键 `Ctrl+1`…`Ctrl+9` 对应前 9 个桌面；若你在系统设置里改过该快捷键，请保持一致。
- **Spaces 策略**每个桌面仍可选：
  - `当前桌面`（`moveToActiveSpace`）：窗口只在创建它的桌面显示
  - `所有桌面`（`canJoinAllSpaces`）：窗口在所有虚拟桌面都可见

> 账号说明：RFB 3.8 标准的 VNC Authentication **只使用密码**，没有用户名字段。`username` 作为元数据保存并展示（便于区分同一 IP 的不同凭据、为将来扩展 Apple 认证 type 30 预留），标准认证时不会发送到服务端。

## 协议支持

| 项目 | 支持 |
|---|---|
| RFB 版本 | 3.8（握手时协商 `RFB 003.008`） |
| 安全类型 | None (1)、VNC Authentication (2, DES challenge-response) |
| 编码 | Raw (0)、CopyRect (1)、DesktopSize 伪编码 (-223) |
| 像素格式 | BGRA32（小端），转换为 RGBA 渲染 |

**已知限制**：
- 不支持 Tight/VNC Auth 之外的认证（如 Apple 账户的 Diffie-Hellman / security type 30）
- `username` 仅作本地元数据，标准 VNC 认证不发送用户名
- 不加密传输，请在可信内网或 VPN 中使用
- 每次帧缓冲更新会重建整张 `CGImage`，高分辨率多开时 CPU 偏高（见下方优化方向）

## 环境要求

- **macOS 11（Big Sur，内部版本号 10.16）及以上**——包含 11 / 12 / 13 / 14 / 15 全系
  - 部署目标已设为 `macOS 11`（`Package.swift` 中的 `.macOS(.v11)`）
  - 代码中未使用 macOS 12/13 专属 API，可在 macOS 11 上原生运行
- **构建工具（二选一，无需完整 Xcode）**：
  - **方式 A：仅装命令行工具**（推荐，体积小、无需 App Store）——见下方"免 Xcode 构建"
  - 方式 B：Xcode 15+（仅当你已安装时）
  - 本工程 `swift-tools-version: 5.5`，兼容 Xcode 13 / Swift 5.5 及更新的工具链
- 目标 VNC 服务端开启屏幕共享 / VNC，并设置密码

## 免 Xcode 构建（推荐）

完整 Xcode 不是必需的。只需要体积约 500 MB 的 **Command Line Tools（命令行工具）**，它随 macOS 系统安装器提供，不经过 App Store。

**第一步**：打开"终端"（Terminal，在 应用程序 → 实用工具 中），执行：

```sh
xcode-select --install
```

弹出安装窗口后点"安装"，同意协议，等待完成（约 5–10 分钟）。

**第二步**：确认工具链就绪：

```sh
swift --version
```

能输出 Swift 版本号即成功。

**第三步**：编译并运行（在 VNCGrid 目录下）：

```sh
cd VNCGrid
swift test -c release          # 运行核心逻辑单元测试
swift build -c release
swift run -c release VNCGrid   # 启动 AppKit 界面与菜单栏
```

> 说明：以 `swift run` 启动的是命令行可执行程序，但仍会创建完整的 AppKit 界面与菜单栏。命令行工具编译出的 `.build/release/VNCGrid` 等价于 Xcode 的 Product，可直接双击运行或放进 `/Applications`。

**如果 `xcode-select --install` 报错**（网络或系统限制）：到 Apple 开发者下载页 https://developer.apple.com/download/all/ 搜索并下载与你的 macOS 版本对应的 "Command Line Tools for Xcode" 的 `.pkg`，双击安装即可，同样不需要完整 Xcode。

## 用 Xcode 构建（可选）

若已安装 Xcode：打开 `Package.swift`，选择 scheme "VNCGrid"，目标 "My Mac"，Cmd+R 运行。若需要标准 `.app` 图标/Info.plist，可在 Xcode 中创建一个 macOS App target 并把 `Sources/VNCGridApp` 的源文件加入该 target。

## 测试

纯逻辑层（布局算法、主机解析）不依赖 AppKit，可直接测试：

```sh
swift test
```

覆盖：窗口数量 1–20 的 frame 数量一致性、窗口不重叠且不越界、网格行列计算、横排/竖排、主机解析与去重、带账号密码的导入解析、桌面模型编解码与旧数据兼容、目标桌面序号规范化与编解码。

## 项目结构

```
Package.swift
Sources/
  VNCGridCore/         纯逻辑层（可测试，无框架依赖）
    HostEntry.swift      主机模型 / 批量解析 / 账号密码解析
    Desk.swift           ★ 桌面配置模型 / Spaces 策略 / 目标桌面序号
    RFBProtocol.swift    RFB 常量 / 像素格式 / 大端读写
    GridLayout.swift     ★ 按窗口数量排列的核心算法
    Keysym.swift         键码 → X11 keysym 映射
  VNCGridApp/          应用层
    VNCConnection.swift  RFB 连接与帧缓冲解码
    VNCAuth.swift        VNC DES 认证
    VNCView.swift        渲染 + 鼠标/键盘输入
    VNCSessionWindowController.swift  单会话窗口
    SessionManager.swift ★ 批量连接 + 桌面分组 + 一键关闭 + 自动排列
    SpaceActivator.swift ★ AppleScript 切换目标 macOS 桌面（辅助功能权限）
    MainViewController.swift  主控制面板（桌面管理区）
    HostStore.swift      主机 / 偏好 / 桌面配置持久化
    AppDelegate.swift    入口
Tests/VNCGridCoreTests/
```

## 来源与致谢

RFB 协议实现参考了公开的 RFB 3.8 规范，以及以下开源项目的设计思路（本项目为独立重写，未复制其源码）：

- `biztalk72/VNCClient` — 原生 macOS AppKit VNC 客户端结构
- `Eden-Sun/vvncc` — sans-IO 的 Swift RFB 协议核心与编码解码设计

上述仓库均未提供开源许可证，故本项目未直接引用其代码，以避免许可证风险。

## 安全提示

- 仅连接你有权访问的主机
- RFB type 2 只认证不加密，避免在不可信网络明文传输
- 主机密码当前随列表保存在本地 JSON（明文），生产使用建议改用 Keychain
