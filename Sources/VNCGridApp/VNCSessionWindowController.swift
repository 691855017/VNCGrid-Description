import AppKit
import VNCGridCore

/// 一个 VNC 会话对应一个可独立关闭的 NSWindow。
final class VNCSessionWindowController: NSWindowController, NSWindowDelegate {

    let connection: VNCConnection
    let host: HostEntry

    /// 窗口被用户关闭时通知会话管理器（用于重新排列）。
    var onClose: ((VNCSessionWindowController) -> Void)?

    private let vncView = VNCView(frame: .zero)
    private var statusLabel = NSTextField(labelWithString: "连接中…")

    init(host: HostEntry) {
        self.host = host
        self.connection = VNCConnection(host: host)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 500),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "\(host.name) — 连接中…"
        window.minSize = NSSize(width: 320, height: 200)
        super.init(window: window)
        window.delegate = self
        setupView()
        setupCallbacks()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupView() {
        guard let content = window?.contentView else { return }

        vncView.autoresizingMask = [.width, .height]
        vncView.frame = content.bounds
        content.addSubview(vncView)

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.alignment = .center
        statusLabel.autoresizingMask = [.width, .minYMargin]
        statusLabel.frame = NSRect(x: 0, y: 0, width: content.bounds.width, height: 20)
        content.addSubview(statusLabel)

        window?.makeFirstResponder(vncView)
    }

    private func setupCallbacks() {
        vncView.connection = connection

        connection.onConnected = { [weak self] width, height, name in
            guard let self = self else { return }
            self.window?.title = "\(self.host.name) — \(name) (\(width)×\(height))"
            self.statusLabel.stringValue = "已连接 · \(width)×\(height)"
        }

        connection.onFramebuffer = { [weak self] buffer, width, height in
            self?.vncView.updateFramebuffer(buffer, width: width, height: height)
        }

        connection.onStateChange = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .connecting:
                self.statusLabel.stringValue = "连接中…"
            case .connected:
                break
            case .disconnected(let reason):
                self.statusLabel.stringValue = "已断开：\(reason)"
                self.window?.title = "\(self.host.name) — 已断开"
            }
        }

        connection.onBell = { NSSound.beep() }
        connection.onClipboard = { text in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }

    func start() {
        connection.connect()
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        connection.disconnect("窗口已关闭")
        onClose?(self)
    }
}
