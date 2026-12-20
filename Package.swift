// swift-tools-version: 5.5
// 说明：为兼容无法安装最新版 Xcode 的环境（如 macOS 11 最高支持 Xcode 13 / Swift 5.5），
// 工具链要求降至 5.5。项目源码未使用 Swift 5.6+ 语言特性，可安全降级。
import PackageDescription

let package = Package(
    name: "VNCGrid",
    // 最低部署目标：macOS 11（Big Sur，早期内部版本号 10.16）。
    // 覆盖 macOS 11.x 及更高全部版本；代码中未使用 macOS 12/13 专属 API。
    platforms: [
        .macOS(.v11)
    ],
    products: [
        .executable(name: "VNCGrid", targets: ["VNCGridApp"])
    ],
    targets: [
        // 纯逻辑层：协议常量、数据解析、窗口布局算法、按键映射。
        // 不依赖 AppKit/Network，可在命令行直接 `swift test` 验证。
        .target(name: "VNCGridCore"),

        // 应用层：网络传输、DES 认证、渲染、多窗口与界面。
        .executableTarget(
            name: "VNCGridApp",
            dependencies: ["VNCGridCore"],
            path: "Sources/VNCGridApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Network"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("Security")
            ]
        ),

        .testTarget(
            name: "VNCGridCoreTests",
            dependencies: ["VNCGridCore"]
        )
    ]
)
