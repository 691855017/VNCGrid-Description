import AppKit
import VNCGridCore

/// 全局会话管理器：负责批量建立连接、维护窗口集合、按窗口数量自动排列。
final class SessionManager {

    static let shared = SessionManager()

    private(set) var sessions: [VNCSessionWindowController] = []

    /// 自动排列开关（连接数变化时重排）。
    var autoArrange: Bool = true
    var arrangeMode: ArrangeMode = .autoGrid
    var spacing: Double = 12
    var targetAspect: Double = 16.0 / 10.0

    /// 会话数量或连接状态变化时回调（供 UI 刷新）。
    var onSessionsChanged: (() -> Void)?

    private init() {}

    // MARK: - 连接管理

    /// 批量连接指定主机。返回的 session 数组顺序与 hosts 一致。
    @discardableResult
    func connect(hosts: [HostEntry]) -> [VNCSessionWindowController] {
        let targets = hosts.filter { $0.enabled }

        // 已连接的不再重复建立
        let existingEndpoints = Set(sessions.map { $0.host.endpoint })
        var created: [VNCSessionWindowController] = []

        for host in targets where !existingEndpoints.contains(host.endpoint) {
            let controller = VNCSessionWindowController(host: host)
            controller.onClose = { [weak self] closed in
                self?.remove(closed)
            }
            sessions.append(controller)
            created.append(controller)
            controller.showWindow(nil)
            controller.start()
        }

        if !created.isEmpty {
            notifyChanged()
            if autoArrange { arrangeWindows() }
        }
        return created
    }

    func disconnectAll() {
        let all = sessions
        sessions.removeAll()
        for session in all {
            session.window?.close()
        }
        notifyChanged()
    }

    func disconnect(host endpoint: String) {
        guard let session = sessions.first(where: { $0.host.endpoint == endpoint }) else { return }
        session.window?.close()
    }

    private func remove(_ session: VNCSessionWindowController) {
        sessions.removeAll { $0 === session }
        notifyChanged()
        if autoArrange { arrangeWindows() }
    }

    private func notifyChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.onSessionsChanged?()
        }
    }

    // MARK: - 窗口排列

    /// 根据当前窗口数量，在屏幕可用区域内重新排列所有窗口。
    func arrangeWindows(animated: Bool = true) {
        let windows = sessions.compactMap { $0.window }
        guard !windows.isEmpty else { return }

        let visibleFrame = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let area = LayoutRect(
            x: Double(visibleFrame.origin.x),
            y: Double(visibleFrame.origin.y),
            width: Double(visibleFrame.width),
            height: Double(visibleFrame.height)
        )

        let layout = GridLayout()
        let frames = layout.frames(
            for: windows.count,
            in: area,
            mode: arrangeMode,
            spacing: spacing,
            targetAspect: targetAspect,
            partial: .center
        )

        for (window, frame) in zip(windows, frames) {
            let rect = NSRect(
                x: frame.x, y: frame.y,
                width: frame.width, height: frame.height
            )
            window.setFrame(rect, display: true, animate: animated)
            window.orderFrontRegardless()
        }
    }
}
