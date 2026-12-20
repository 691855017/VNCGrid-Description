# VNCGrid

macOS 上的批量 VNC 监控工具：一次导入多台主机的 IP，自动建立多个 VNC 连接，并**依据当前监控窗口数量自动排列窗口**（网格 / 横排 / 竖排 / 层叠）。

原生 AppKit + Swift，RFB 3.8 协议栈自主实现，无第三方依赖。

> **重要说明**：本项目是原生 **macOS** 应用，不是 iOS 应用。iOS/iPadOS 的沙盒机制不允许第三方 App 自由创建和排列多个系统窗口，"按监控窗口数量排列窗口"只有 macOS（NSWindow）才能原生实现。如果你确实需要 iOS 端，请改为"App 内监控墙网格"（UICollectionView 平铺多个画面）的方案。

---

## 功能

- **批量导入主机**：从 `.txt` / `.csv` 导入，每行一个，支持
  - `192.168.1.10`
  - `192.168.1.10:5900`
  - `名称, 192.168.1.10:5900`
  - 自动按 `host:port` 去重、跳过注释行（`#`）
- **批量连接**：一键连接全部启用的主机，每台一个独立窗口
- **自动窗口排列**（核心）：连接数变化时自动重排
  - 自动网格：根据窗口数量与屏幕宽高比，计算最接近目标比例的行列数
  - 水平平铺 / 垂直平铺 / 层叠
  - 可配置间距与目标宽高比；不满一行时居中
- **远程控制**：鼠标左/右键、拖动、滚轮；键盘按键与修饰键（已内置常用键码 → X11 keysym 映射）
- **剪贴板同步**：接收服务器 `ServerCutText`
- **状态显示**：主面板实时显示每台主机是否已连接
- **本地持久化**：主机列表与排列偏好保存在 `~/Library/Application Support/VNCGrid/`

## 协议支持

| 项目 | 支持 |
|---|---|
| RFB 版本 | 3.8（握手时协商 `RFB 003.008`） |
| 安全类型 | None (1)、VNC Authentication (2, DES challenge-response) |
| 编码 | Raw (0)、CopyRect (1)、DesktopSize 伪编码 (-223) |
| 像素格式 | BGRA32（小端），转换为 RGBA 渲染 |

**已知限制**：
- 不支持 Tight/VNC Auth 之外的认证（如 Apple 账户的 Diffie-Hellman / security type 30）
- 不加密传输，请在可信内网或 VPN 中使用
- 每次帧缓冲更新会重建整张 `CGImage`，高分辨率多开时 CPU 偏高（见下方优化方向）

## 环境要求

- **macOS 11（Big Sur，内部版本号 10.16）及以上**——包含 11 / 12 / 13 / 14 / 15 全系
  - 部署目标已设为 `macOS 11`（`Package.swift` 中的 `.macOS(.v11)`）
  - 代码中未使用 macOS 12/13 专属 API，可在 macOS 11 上原生运行
- **构建工具**：Xcode 15+（Swift 5.9）——编译工具链版本 ≥ 最低系统版本，用较新 Xcode 编译出的程序可回退运行在 macOS 11 上
- 目标 VNC 服务端开启屏幕共享 / VNC，并设置密码

## 构建与运行

```sh
# 1) 直接用 Xcode 打开 Package.swift
open Package.swift

# 2) 选择 scheme "VNCGrid"，目标选择 "My Mac"，Cmd+R 运行
```

命令行方式：

```sh
swift build -c release
swift run -c release VNCGrid
```

> 说明：以 `swift run` 启动的是命令行可执行程序，但仍会创建完整的 AppKit 界面与菜单栏。若需要标准 `.app` 图标/Info.plist，可在 Xcode 中创建一个 macOS App target 并把 `Sources/VNCGridApp` 的源文件加入该 target。

## 测试

纯逻辑层（布局算法、主机解析）不依赖 AppKit，可直接测试：

```sh
swift test
```

覆盖：窗口数量 1–20 的 frame 数量一致性、窗口不重叠且不越界、网格行列计算、横排/竖排、主机解析与去重。

## 项目结构

```
Package.swift
Sources/
  VNCGridCore/         纯逻辑层（可测试，无框架依赖）
    HostEntry.swift      主机模型与批量解析
    RFBProtocol.swift    RFB 常量 / 像素格式 / 大端读写
    GridLayout.swift     ★ 按窗口数量排列的核心算法
    Keysym.swift         键码 → X11 keysym 映射
  VNCGridApp/          应用层
    VNCConnection.swift  RFB 连接与帧缓冲解码
    VNCAuth.swift        VNC DES 认证
    VNCView.swift        渲染 + 鼠标/键盘输入
    VNCSessionWindowController.swift  单会话窗口
    SessionManager.swift ★ 批量连接 + 自动排列协调
    MainViewController.swift  主控制面板
    HostStore.swift      本地持久化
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
