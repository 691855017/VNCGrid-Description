import AppKit
import VNCGridCore

/// 主控制面板：管理主机列表、批量连接、排列参数。
final class MainViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {

    private let store = HostStore.shared
    private let sessionManager = SessionManager.shared

    private let tableView = NSTableView()
    private let statusLabel = NSTextField(labelWithString: "就绪")
    private let modePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let autoArrangeCheckbox = NSButton(checkboxWithTitle: "连接数变化时自动排列", target: nil, action: nil)
    private let spacingField = NSTextField(frame: .zero)
    private let aspectField = NSTextField(frame: .zero)
    private let passwordField = NSSecureTextField(frame: .zero)

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 720, height: 520))
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
        loadSettingsIntoUI()
        store.load()
        tableView.reloadData()
        updateStatus()

        sessionManager.onSessionsChanged = { [weak self] in
            DispatchQueue.main.async { self?.tableView.reloadData() }
        }
    }

    // MARK: - UI 构建

    private func buildUI() {
        // 表格列
        let enabledColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("enabled"))
        enabledColumn.title = "启用"
        enabledColumn.width = 44
        let nameColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        nameColumn.title = "名称"
        nameColumn.width = 160
        let hostColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("host"))
        hostColumn.title = "地址"
        hostColumn.width = 180
        let statusColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("status"))
        statusColumn.title = "状态"
        statusColumn.width = 140

        [enabledColumn, nameColumn, hostColumn, statusColumn].forEach { tableView.addTableColumn($0) }
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 26
        tableView.doubleAction = #selector(connectSelected(_:))
        tableView.target = self
        tableView.style = .inset

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.documentView = tableView
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        // 按钮行
        let addButton = NSButton(title: "添加", target: self, action: #selector(addHost(_:)))
        let importButton = NSButton(title: "批量导入…", target: self, action: #selector(importHosts(_:)))
        let removeButton = NSButton(title: "移除选中", target: self, action: #selector(removeSelected(_:)))
        let connectButton = NSButton(title: "连接选中", target: self, action: #selector(connectSelected(_:)))
        let connectAllButton = NSButton(title: "连接全部", target: self, action: #selector(connectAll(_:)))
        let disconnectAllButton = NSButton(title: "断开全部", target: self, action: #selector(disconnectAll(_:)))
        let arrangeButton = NSButton(title: "立即排列", target: self, action: #selector(arrangeNow(_:)))

        let buttonRow = NSStackView(views: [
            addButton, importButton, removeButton,
            connectButton, connectAllButton, disconnectAllButton, arrangeButton
        ])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 8
        buttonRow.translatesAutoresizingMaskIntoConstraints = false

        // 排列参数行
        modePopup.removeAllItems()
        modePopup.addItems(withTitles: ArrangeMode.allCases.map { $0.rawValue })
        autoArrangeCheckbox.target = self
        autoArrangeCheckbox.action = #selector(toggleAutoArrange(_:))

        spacingField.stringValue = "12"
        spacingField.font = .systemFont(ofSize: 12)
        spacingField.bezelStyle = .roundedBezel
        aspectField.stringValue = "1.6"
        aspectField.font = .systemFont(ofSize: 12)
        aspectField.bezelStyle = .roundedBezel

        passwordField.placeholderString = "VNC 密码（可选）"
        passwordField.font = .systemFont(ofSize: 12)
        passwordField.bezelStyle = .roundedBezel

        let settingsRow = NSStackView(views: [
            NSTextField(labelWithString: "排列方式："), modePopup,
            autoArrangeCheckbox,
            NSTextField(labelWithString: "间距："), spacingField,
            NSTextField(labelWithString: "宽高比："), aspectField,
            NSTextField(labelWithString: "密码："), passwordField
        ])
        settingsRow.orientation = .horizontal
        settingsRow.spacing = 8
        settingsRow.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(buttonRow)
        view.addSubview(scrollView)
        view.addSubview(settingsRow)
        view.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            buttonRow.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            buttonRow.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            buttonRow.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            scrollView.topAnchor.constraint(equalTo: buttonRow.bottomAnchor, constant: 12),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            scrollView.bottomAnchor.constraint(equalTo: settingsRow.topAnchor, constant: -12),

            settingsRow.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            settingsRow.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            settingsRow.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -8),

            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            statusLabel.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -12),
        ])
    }

    private func loadSettingsIntoUI() {
        let s = store.settings
        autoArrangeCheckbox.state = s.autoArrange ? .on : .off
        if let mode = ArrangeMode(rawValue: s.arrangeMode),
           let index = ArrangeMode.allCases.firstIndex(of: mode) {
            modePopup.selectItem(at: index)
        }
        spacingField.stringValue = String(format: "%.0f", s.spacing)
        aspectField.stringValue = String(format: "%.2f", s.targetAspect)
        passwordField.stringValue = s.password
        modePopup.target = self
        modePopup.action = #selector(settingsChanged(_:))
        spacingField.target = self
        spacingField.action = #selector(settingsChanged(_:))
        aspectField.target = self
        aspectField.action = #selector(settingsChanged(_:))
        passwordField.target = self
        passwordField.action = #selector(settingsChanged(_:))
    }

    // MARK: - 表格数据源

    func numberOfRows(in tableView: NSTableView) -> Int {
        store.hosts.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let host = store.hosts[row]
        let identifier = tableColumn?.identifier ?? NSUserInterfaceItemIdentifier("cell")

        switch identifier.rawValue {
        case "enabled":
            let button = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggleHost(_:)))
            button.state = host.enabled ? .on : .off
            button.tag = row
            return button

        case "name":
            let field = NSTextField(labelWithString: host.name)
            field.lineBreakMode = .byTruncatingTail
            return field

        case "host":
            let field = NSTextField(labelWithString: host.endpoint)
            field.lineBreakMode = .byTruncatingTail
            return field

        case "status":
            let connected = sessionManager.sessions.contains { $0.host.endpoint == host.endpoint }
            let field = NSTextField(labelWithString: connected ? "● 已连接" : "○ 未连接")
            field.textColor = connected ? .systemGreen : .secondaryLabelColor
            return field

        default:
            return nil
        }
    }

    // MARK: - 操作

    @objc private func addHost(_ sender: Any) {
        let alert = NSAlert()
        alert.messageText = "添加主机"
        alert.informativeText = "输入 IP 或主机名，可带端口（默认 5900）。\n格式：192.168.1.10 或 192.168.1.10:5900"
        alert.addButton(withTitle: "添加")
        alert.addButton(withTitle: "取消")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        input.placeholderString = "192.168.1.10:5900"
        alert.accessoryView = input

        guard alert.runModal() == .alertFirstButtonReturn,
              let host = HostEntry.parse(line: input.stringValue) else { return }
        store.addHosts([host])
        tableView.reloadData()
    }

    @objc private func importHosts(_ sender: Any) {
        let panel = NSOpenPanel()
        panel.title = "批量导入主机列表"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedFileTypes = ["txt", "csv", "text", ""]
        panel.message = "每行一个主机，支持 host / host:port / name,host,port"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            showError("无法读取文件（请使用 UTF-8 编码）")
            return
        }
        let parsed = HostEntry.parse(text: text)
        store.addHosts(parsed)
        tableView.reloadData()
        updateStatus("已导入 \(parsed.count) 个主机（去重后）")
    }

    @objc private func removeSelected(_ sender: Any) {
        let row = tableView.selectedRow
        guard row >= 0, row < store.hosts.count else { return }
        store.removeHost(id: store.hosts[row].id)
        tableView.reloadData()
    }

    @objc private func connectSelected(_ sender: Any) {
        let row = tableView.selectedRow
        guard row >= 0, row < store.hosts.count else {
            connectAll(sender)
            return
        }
        var target = store.hosts[row]
        target.password = store.settings.password
        sessionManager.connect(hosts: [target])
        updateStatus()
    }

    @objc private func connectAll(_ sender: Any) {
        let password = store.settings.password
        let targets = store.hosts.filter { $0.enabled }.map { h -> HostEntry in
            var copy = h
            if copy.password.isEmpty { copy.password = password }
            return copy
        }
        guard !targets.isEmpty else {
            updateStatus("没有可连接的主机")
            return
        }
        sessionManager.connect(hosts: targets)
        updateStatus("正在连接 \(targets.count) 个主机…")
    }

    @objc private func disconnectAll(_ sender: Any) {
        sessionManager.disconnectAll()
        updateStatus("已断开全部连接")
        tableView.reloadData()
    }

    @objc private func arrangeNow(_ sender: Any) {
        readSettingsFromUI()
        sessionManager.arrangeWindows()
        updateStatus("已重新排列 \(sessionManager.sessions.count) 个窗口")
    }

    @objc private func toggleAutoArrange(_ sender: Any) {
        settingsChanged(sender)
    }

    @objc private func toggleHost(_ sender: NSButton) {
        let row = sender.tag
        guard row >= 0, row < store.hosts.count else { return }
        store.hosts[row].enabled = sender.state == .on
        store.saveHosts()
    }

    @objc private func settingsChanged(_ sender: Any) {
        readSettingsFromUI()
        store.saveSettings()
        if autoArrangeCheckbox.state == .on {
            sessionManager.arrangeWindows()
        }
    }

    private func readSettingsFromUI() {
        let mode = ArrangeMode.allCases[modePopup.indexOfSelectedItem.clamped(to: 0...ArrangeMode.allCases.count - 1)]
        store.settings.autoArrange = autoArrangeCheckbox.state == .on
        store.settings.arrangeMode = mode.rawValue
        store.settings.spacing = Double(spacingField.stringValue) ?? 12
        store.settings.targetAspect = Double(aspectField.stringValue) ?? 1.6
        store.settings.password = passwordField.stringValue

        sessionManager.autoArrange = store.settings.autoArrange
        sessionManager.arrangeMode = mode
        sessionManager.spacing = store.settings.spacing
        sessionManager.targetAspect = store.settings.targetAspect
    }

    private func updateStatus(_ text: String? = nil) {
        if let text = text {
            statusLabel.stringValue = text
        } else {
            let total = store.hosts.count
            let connected = sessionManager.sessions.count
            statusLabel.stringValue = "主机 \(total) 个 · 已连接 \(connected) 个窗口"
        }
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "错误"
        alert.informativeText = message
        alert.runModal()
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
