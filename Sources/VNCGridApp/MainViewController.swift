import AppKit
import VNCGridCore

/// 主控制面板：管理主机列表、桌面配置、批量连接、排列参数与一键关闭。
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

    // 桌面管理区
    private let deskPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let deskNameField = NSTextField(frame: .zero)
    private let deskPolicyPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let deskSpaceField = NSTextField(frame: .zero)
    private let deskStatusLabel = NSTextField(labelWithString: "未打开桌面")

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 780, height: 660))
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
        loadSettingsIntoUI()
        store.load()
        reloadDesks()
        tableView.reloadData()
        updateStatus()

        sessionManager.defaultPassword = store.settings.password
        sessionManager.onSessionsChanged = { [weak self] in
            DispatchQueue.main.async {
                self?.tableView.reloadData()
                self?.updateDeskStatus()
                self?.updateStatus()
            }
        }
    }

    // MARK: - UI 构建

    private func buildUI() {
        let enabledColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("enabled"))
        enabledColumn.title = "启用"
        enabledColumn.width = 40
        let nameColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        nameColumn.title = "名称"
        nameColumn.width = 120
        let hostColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("host"))
        hostColumn.title = "地址"
        hostColumn.width = 150
        let accountColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("account"))
        accountColumn.title = "账号"
        accountColumn.width = 90
        let statusColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("status"))
        statusColumn.title = "状态"
        statusColumn.width = 110

        [enabledColumn, nameColumn, hostColumn, accountColumn, statusColumn]
            .forEach { tableView.addTableColumn($0) }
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

        // 第一行：主机操作
        let addButton = NSButton(title: "添加", target: self, action: #selector(addHost(_:)))
        let importButton = NSButton(title: "批量导入…", target: self, action: #selector(importHosts(_:)))
        let removeButton = NSButton(title: "移除选中", target: self, action: #selector(removeSelected(_:)))
        let connectButton = NSButton(title: "连接选中", target: self, action: #selector(connectSelected(_:)))
        let connectAllButton = NSButton(title: "连接全部", target: self, action: #selector(connectAll(_:)))
        let arrangeButton = NSButton(title: "立即排列", target: self, action: #selector(arrangeNow(_:)))

        let buttonRow = NSStackView(views: [
            addButton, importButton, removeButton,
            connectButton, connectAllButton, arrangeButton
        ])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 6
        buttonRow.translatesAutoresizingMaskIntoConstraints = false

        // 第二行：桌面管理
        deskNameField.placeholderString = "新桌面名称"
        deskNameField.font = .systemFont(ofSize: 12)
        deskNameField.bezelStyle = .roundedBezel

        deskPolicyPopup.removeAllItems()
        deskPolicyPopup.addItems(withTitles: DeskSpacePolicy.allCases.map { $0.rawValue })

        deskSpaceField.placeholderString = "目标桌面 1-9"
        deskSpaceField.font = .systemFont(ofSize: 12)
        deskSpaceField.bezelStyle = .roundedBezel

        let grantAccessButton = NSButton(
            title: "授权桌面控制", target: self, action: #selector(grantAccessibility(_:))
        )
        let saveDeskButton = NSButton(title: "保存桌面", target: self, action: #selector(saveDesk(_:)))
        let deleteDeskButton = NSButton(title: "删除桌面", target: self, action: #selector(deleteDesk(_:)))
        let openDeskButton = NSButton(title: "打开此桌面", target: self, action: #selector(openDesk(_:)))
        let closeDeskButton = NSButton(title: "关闭此桌面", target: self, action: #selector(closeDesk(_:)))
        let closeCurrentButton = NSButton(title: "关闭当前桌面", target: self, action: #selector(closeCurrentDesk(_:)))

        let deskRow = NSStackView(views: [
            NSTextField(labelWithString: "桌面："), deskPopup, deskNameField,
            saveDeskButton, deleteDeskButton,
            NSTextField(labelWithString: "Spaces："), deskPolicyPopup,
            NSTextField(labelWithString: "目标桌面："), deskSpaceField,
            openDeskButton, closeDeskButton, closeCurrentButton,
            grantAccessButton
        ])
        deskRow.orientation = .horizontal
        deskRow.spacing = 6
        deskRow.translatesAutoresizingMaskIntoConstraints = false

        deskStatusLabel.font = .systemFont(ofSize: 11)
        deskStatusLabel.textColor = .secondaryLabelColor
        deskStatusLabel.translatesAutoresizingMaskIntoConstraints = false

        // 第三行：排列参数 + 密码 + 一键关闭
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

        passwordField.placeholderString = "默认 VNC 密码（可选）"
        passwordField.font = .systemFont(ofSize: 12)
        passwordField.bezelStyle = .roundedBezel

        let closeAllButton = NSButton(title: "关闭所有窗口", target: self, action: #selector(disconnectAll(_:)))

        let settingsRow = NSStackView(views: [
            NSTextField(labelWithString: "排列："), modePopup, autoArrangeCheckbox,
            NSTextField(labelWithString: "间距："), spacingField,
            NSTextField(labelWithString: "比例："), aspectField,
            NSTextField(labelWithString: "密码："), passwordField, closeAllButton
        ])
        settingsRow.orientation = .horizontal
        settingsRow.spacing = 6
        settingsRow.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(buttonRow)
        view.addSubview(deskRow)
        view.addSubview(deskStatusLabel)
        view.addSubview(scrollView)
        view.addSubview(settingsRow)
        view.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            buttonRow.topAnchor.constraint(equalTo: view.topAnchor, constant: 14),
            buttonRow.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            buttonRow.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            deskRow.topAnchor.constraint(equalTo: buttonRow.bottomAnchor, constant: 10),
            deskRow.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            deskRow.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            deskStatusLabel.topAnchor.constraint(equalTo: deskRow.bottomAnchor, constant: 6),
            deskStatusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            deskStatusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            scrollView.topAnchor.constraint(equalTo: deskStatusLabel.bottomAnchor, constant: 8),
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

    // MARK: - 桌面管理

    private func reloadDesks() {
        deskPopup.removeAllItems()
        if store.desks.isEmpty {
            deskPopup.addItem(withTitle: "（尚无桌面配置）")
        } else {
            deskPopup.addItems(withTitles: store.desks.map { $0.name })
        }
        deskPopup.target = self
        deskPopup.action = #selector(deskSelectionChanged(_:))
        if let space = selectedDesk()?.targetSpace {
            deskSpaceField.stringValue = String(space)
        } else {
            deskSpaceField.stringValue = ""
        }
        updateDeskStatus()
    }

    @objc private func deskSelectionChanged(_ sender: Any) {
        if let space = selectedDesk()?.targetSpace {
            deskSpaceField.stringValue = String(space)
        } else {
            deskSpaceField.stringValue = ""
        }
        updateDeskStatus()
    }

    @objc private func grantAccessibility(_ sender: Any) {
        if SpaceActivator.isTrusted {
            updateStatus("桌面控制已授权")
            return
        }
        _ = SpaceActivator.requestAccess()
        SpaceActivator.openAccessibilitySettings()
        updateStatus("请在系统设置中勾选本 App 的辅助功能权限，然后重试")
    }

    private func selectedDesk() -> Desk? {
        let index = deskPopup.indexOfSelectedItem
        guard index >= 0, index < store.desks.count else { return nil }
        return store.desks[index]
    }

    private func updateDeskStatus() {
        guard let desk = selectedDesk() else {
            deskStatusLabel.stringValue = "未定义桌面配置 · 先添加主机，再输入名称点「保存桌面」"
            return
        }
        let openCount = sessionManager.windowCount(forDesk: desk.id)
        let active = sessionManager.activeDeskID == desk.id
        let spaceText = desk.targetSpace.map { " · 目标桌面 \($0)" } ?? ""
        deskStatusLabel.stringValue = "\(desk.name) · \(desk.hosts.count) 个 IP · 已开 \(openCount) 窗口\(spaceText)\(active ? " · 当前桌面" : "")"
    }

    @objc private func saveDesk(_ sender: Any) {
        let name = deskNameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            showError("请输入桌面名称")
            return
        }
        let enabledHosts = store.hosts.filter { $0.enabled }
        guard !enabledHosts.isEmpty else {
            showError("主机列表为空，请先添加或导入 IP")
            return
        }
        let policy = DeskSpacePolicy.allCases[
            deskPolicyPopup.indexOfSelectedItem.clamped(to: 0...DeskSpacePolicy.allCases.count - 1)
        ]
        let mode = ArrangeMode.allCases[
            modePopup.indexOfSelectedItem.clamped(to: 0...ArrangeMode.allCases.count - 1)
        ]
        let prepared = enabledHosts.map { h -> HostEntry in
            var copy = h
            if copy.password.isEmpty { copy.password = passwordField.stringValue }
            return copy
        }
        let spacingValue = Double(spacingField.stringValue) ?? 12
        let aspectValue = Double(aspectField.stringValue) ?? 1.6
        let targetSpace = Int(deskSpaceField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines))

        if let existing = selectedDesk() {
            let updated = Desk(
                id: existing.id, name: name, hosts: prepared, arrangeMode: mode,
                spacing: spacingValue, targetAspect: aspectValue, spacePolicy: policy,
                targetSpace: targetSpace
            )
            store.updateDesk(updated)
        } else {
            let desk = Desk(
                name: name, hosts: prepared, arrangeMode: mode,
                spacing: spacingValue, targetAspect: aspectValue, spacePolicy: policy,
                targetSpace: targetSpace
            )
            store.addDesk(desk)
        }
        reloadDesks()
        deskNameField.stringValue = ""
        updateStatus("桌面「\(name)」已保存（\(prepared.count) 个 IP）")
    }

    @objc private func deleteDesk(_ sender: Any) {
        guard let desk = selectedDesk() else {
            showError("请先选择一个桌面")
            return
        }
        if sessionManager.activeDeskID == desk.id {
            sessionManager.closeDesk(id: desk.id)
        }
        store.removeDesk(id: desk.id)
        reloadDesks()
        updateStatus("桌面「\(desk.name)」已删除")
    }

    @objc private func openDesk(_ sender: Any) {
        guard let desk = selectedDesk() else {
            showError("请先保存一个桌面配置")
            return
        }
        var permissionHint = ""
        if let space = desk.targetSpace, !SpaceActivator.isTrusted {
            permissionHint = "（未获辅助功能授权，未能切到桌面 \(space)；点「授权桌面控制」后重试）"
        }
        sessionManager.defaultPassword = passwordField.stringValue
        sessionManager.openDesk(desk)
        updateDeskStatus()
        updateStatus("已打开桌面「\(desk.name)」，正在连接 \(desk.hosts.count) 个 IP…\(permissionHint)")
    }

    @objc private func closeDesk(_ sender: Any) {
        guard let desk = selectedDesk() else { return }
        sessionManager.closeDesk(id: desk.id)
        updateDeskStatus()
        updateStatus("已关闭桌面「\(desk.name)」的全部窗口")
    }

    @objc private func closeCurrentDesk(_ sender: Any) {
        guard sessionManager.activeDeskID != nil else {
            updateStatus("当前没有打开的桌面")
            return
        }
        sessionManager.closeCurrentDesk()
        updateDeskStatus()
        updateStatus("已关闭当前桌面的全部窗口")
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

        case "account":
            let field = NSTextField(labelWithString: host.username.isEmpty ? "—" : host.username)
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

    // MARK: - 主机操作

    @objc private func addHost(_ sender: Any) {
        let alert = NSAlert()
        alert.messageText = "添加主机"
        alert.informativeText = "支持：IP / IP:端口 / IP:端口, 账号, 密码, 名称"
        alert.addButton(withTitle: "添加")
        alert.addButton(withTitle: "取消")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        input.placeholderString = "192.168.1.10:5900, admin, pass"
        alert.accessoryView = input

        guard alert.runModal() == .alertFirstButtonReturn,
              var host = HostEntry.parseWithCredentials(line: input.stringValue) else { return }
        if host.password.isEmpty { host.password = passwordField.stringValue }
        store.addHosts([host])
        tableView.reloadData()
        updateStatus("已添加 \(host.endpoint)")
    }

    @objc private func importHosts(_ sender: Any) {
        let panel = NSOpenPanel()
        panel.title = "批量导入主机列表"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedFileTypes = ["txt", "csv", "text", ""]
        panel.message = "每行：IP:端口, 账号, 密码, 名称（账号密码可省略）"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            showError("无法读取文件（请使用 UTF-8 编码）")
            return
        }
        var parsed = HostEntry.parseWithCredentials(text: text)
        let defaultPwd = passwordField.stringValue
        if !defaultPwd.isEmpty {
            parsed = parsed.map { h in
                var copy = h
                if copy.password.isEmpty { copy.password = defaultPwd }
                return copy
            }
        }
        store.addHosts(parsed)
        tableView.reloadData()
        updateStatus("已导入 \(parsed.count) 个主机（按 IP:端口 去重）")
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
        if target.password.isEmpty { target.password = store.settings.password }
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
        updateDeskStatus()
        updateStatus("已关闭全部 VNC 窗口")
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

        sessionManager.defaultPassword = passwordField.stringValue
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
