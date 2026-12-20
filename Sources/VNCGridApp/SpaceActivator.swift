import AppKit
import ApplicationServices
import VNCGridCore

/// 通过 AppleScript 控制 macOS 切换到指定的虚拟桌面（Space）。
///
/// 为什么需要它：AppKit 公开 API 无法把窗口直接投放到第 N 个桌面，
/// 但 macOS 默认把 Ctrl+1…Ctrl+9 绑定为"切换到桌面 1…9"。
/// 因此打开桌面时先用 System Events 发出对应按键切到目标 Space，
/// 再创建窗口，窗口就会落在创建时所在的桌面——这是无需私有 API 的可靠路径。
///
/// 权限：发送系统按键需要"辅助功能"（Accessibility）授权。
/// 本工具是独立 AppKit 应用（非沙盒），直接在自身进程发 Apple 事件即可，
/// 不需要 macos-native-bridge 的沙盒桥接应用。
enum SpaceActivator {

    /// Ctrl+数字对应的虚拟键码（索引 0 未用，1...9 对应数字键）。
    private static let numberKeyCodes: [Int] = [
        0,   // 0 不用
        18,  // 1
        19,  // 2
        20,  // 3
        21,  // 4
        23,  // 5
        22,  // 6
        26,  // 7
        28,  // 8
        25   // 9
    ]

    /// 当前进程是否已获得辅助功能权限。
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// 请求辅助功能权限（首次调用会弹出系统授权提示）。
    /// - returns: 调用后是否已获得授权（用户可能在弹窗后仍需去系统设置勾选）。
    @discardableResult
    static func requestAccess() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options: CFDictionary = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// 打开系统设置的"辅助功能"授权页面，供用户手动勾选本 App。
    static func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        else { return }
        NSWorkspace.shared.open(url)
    }

    /// 切换到指定桌面。
    /// - parameter number: 目标桌面序号（1...9）。
    /// - returns: AppleScript 是否执行成功（权限不足或序号越界返回 false）。
    @discardableResult
    static func switchToSpace(_ number: Int) -> Bool {
        guard number >= SpaceNumber.min, number <= SpaceNumber.max,
              number < numberKeyCodes.count else { return false }
        guard isTrusted else {
            NSLog("VNCGrid: 切换桌面失败，缺少辅助功能权限")
            return false
        }

        let code = numberKeyCodes[number]
        let source = "tell application \"System Events\" to key code \(code) using {control down}"
        var error: NSDictionary?
        let script = NSAppleScript(source: source)
        _ = script?.executeAndReturnError(&error)
        if let error = error {
            NSLog("VNCGrid: AppleScript 切换桌面失败: \(error)")
            return false
        }

        // 桌面切换有动画，短暂等待让切换完成，再创建窗口才会落在目标桌面。
        Thread.sleep(forTimeInterval: 0.35)
        return true
    }
}
