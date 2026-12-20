import AppKit
import VNCGridCore

/// 全局会话管理器：批量连接、按桌面分组、一键关闭、按窗口数量自动排列。
final class SessionManager {

    static let shared = SessionManager()

    private(set) var sessions: [VNCSessionWindowController] = []

    /// 当前正在使用的桌面配置 ID（nil 表示无活动桌面）。
    private(set) var activeDeskID: UUID?

    /// 自动排列开关（连接数变化时重排）。
    var autoArrange: Bool = true
    var arrangeMode: ArrangeMode = .autoGrid
    var spacing: Double = 12
    var targetAspect: Double = 16.0 / 10.0

    /// 会话数量或连接状态变化时回调（供 UI 刷新）。
    var onSessionsChanged: (() -> Void)?

    private init() {}

    // MARK: - 连接管理

    /// 批量连接指定主机（手动连接，deskID = nil）。
    @discardableResult
    func connect(hosts: [HostEntry]) -> [VNCSessionWindowController] {
        connect(hosts: hosts, deskID: nil, spacePolicy: .activeSpace)
    }

    /// 内部：批量连接并可指定所属桌面与 Spaces 策略。
    @discardableResult
    private func connect(
        hosts: [HostEntry],
        deskID: UUID?,
        spacePolicy: DeskSpacePolicy
    ) -> [VNCSessionWindowController] {
        let targets = hosts.filter { $0.enabled }

        let existingEndpoints = Set(sessions.map { $0.host.endpoint })
        var created: [VNCSessionWindowController] = []

        for host in targets where !existingEndpoints.contains(host.endpoint) {
            let controller = VNCSessionWindowController(
                host: host, deskID: deskID, spacePolicy: spacePolicy
            )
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
            if autoArrange { arrangeWindows(deskID: deskID) }
        }
        return created
    }

    // MARK: - 桌面操作

    /// 打开一个桌面：先关闭当前桌面的窗口，再应用该桌面的排列参数并批量连接其 IP。
    @discardableResult
    func openDesk(_ desk: Desk) -> [VNCSessionWindowController] {
        // 若已有活动桌面且与目标不同，先关闭它（避免窗口混杂）
        if let current = activeDeskID, current != desk.id {
            closeDesk(id: current)
        }
        activeDeskID = desk.id
        arrangeMode = desk.arrangeMode
        spacing = desk.spacing
        targetAspect = desk.targetAspect

        // 真实桌面切换：先切到目标 Space，随后创建的窗口会落在该桌面。
        if let space = desk.targetSpace {
            _ = SpaceActivator.switchToSpace(space)
        }

        let prepared = desk.uniqueHosts.map { h -> HostEntry in
            var copy = h
            if copy.password.isEmpty { copy.password = defaultPassword }
            return copy
        }
        let created = connect(hosts: prepared, deskID: desk.id, spacePolicy: desk.spacePolicy)
        notifyChanged()
        return created
    }

    /// 关闭指定桌面的所有 VNC 窗口。
    func closeDesk(id: UUID) {
        let targets = sessions.filter { $0.deskID == id }
        for session in targets {
            session.window?.close()
        }
        if activeDeskID == id { activeDeskID = nil }
        notifyChanged()
    }

    /// 关闭当前活动桌面的所有 VNC 窗口。
    func closeCurrentDesk() {
        guard let id = activeDeskID else { return }
        closeDesk(id: id)
    }

    /// 一键关闭所有 VNC 窗口（含手动连接的）。
    func disconnectAll() {
        let all = sessions
        sessions.removeAll()
        activeDeskID = nil
        for session in all {
            session.window?.close()
        }
        notifyChanged()
    }

    func disconnect(host endpoint: String) {
        guard let session = sessions.first(where: { $0.host.endpoint == endpoint }) else { return }
        session.window?.close()
    }

    /// 当前桌面的窗口数。
    func windowCount(forDesk id: UUID? = nil) -> Int {
        guard let id = id else { return sessions.count }
        return sessions.filter { $0.deskID == id }.count
    }

    /// 默认密码（由主界面同步进来，用于导入时未指定密码的主机）。
    var defaultPassword: String = ""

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

    /// 根据窗口数量，在屏幕可用区域内重新排列窗口。
    /// - parameter deskID: 仅排列指定桌面的窗口；nil 表示排列全部。
    func arrangeWindows(animated: Bool = true, deskID: UUID? = nil) {
        let targets = deskID == nil ? sessions : sessions.filter { $0.deskID == deskID }
        let windows = targets.compactMap { $0.window }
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
