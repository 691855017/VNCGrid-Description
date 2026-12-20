// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VNCGrid",
    platforms: [
        .macOS(.v13)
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
