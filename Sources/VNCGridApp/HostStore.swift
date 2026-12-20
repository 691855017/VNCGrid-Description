import Foundation
import VNCGridCore

/// 主机列表、偏好设置、桌面配置的本地持久化（JSON 文件，放在 Application Support）。
final class HostStore {

    static let shared = HostStore()

    private let fileManager = FileManager.default
    private let hostsURL: URL
    private let settingsURL: URL
    private let desksURL: URL

    var hosts: [HostEntry] = []
    /// 用户定义的桌面配置（每个桌面绑定一组 IP + 排列方式）。
    var desks: [Desk] = []

    struct Settings: Codable {
        var autoArrange: Bool = true
        var arrangeMode: String = ArrangeMode.autoGrid.rawValue
        var spacing: Double = 12
        var targetAspect: Double = 16.0 / 10.0
        /// 全局默认 VNC 密码：批量导入未单独指定密码的主机使用该密码。
        var password: String = ""
    }
    var settings = Settings()

    private init() {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let directory = appSupport.appendingPathComponent("VNCGrid", isDirectory: true)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        hostsURL = directory.appendingPathComponent("hosts.json")
        settingsURL = directory.appendingPathComponent("settings.json")
        desksURL = directory.appendingPathComponent("desks.json")
        load()
    }

    // MARK: - 读写

    func load() {
        if let data = try? Data(contentsOf: hostsURL),
           let decoded = try? JSONDecoder().decode([HostEntry].self, from: data) {
            hosts = decoded
        }
        if let data = try? Data(contentsOf: settingsURL),
           let decoded = try? JSONDecoder().decode(Settings.self, from: data) {
            settings = decoded
        }
        if let data = try? Data(contentsOf: desksURL),
           let decoded = try? JSONDecoder().decode([Desk].self, from: data) {
            desks = decoded
        }
    }

    func saveHosts() {
        guard let data = try? JSONEncoder().encode(hosts) else { return }
        try? data.write(to: hostsURL, options: .atomic)
    }

    func saveSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        try? data.write(to: settingsURL, options: .atomic)
    }

    func saveDesks() {
        guard let data = try? JSONEncoder().encode(desks) else { return }
        try? data.write(to: desksURL, options: .atomic)
    }

    // MARK: - 主机操作

    func addHosts(_ newHosts: [HostEntry]) {
        var existing = Set(hosts.map { $0.endpoint })
        for host in newHosts where !existing.contains(host.endpoint) {
            hosts.append(host)
            existing.insert(host.endpoint)
        }
        saveHosts()
    }

    func removeHost(id: UUID) {
        hosts.removeAll { $0.id == id }
        saveHosts()
    }

    func updateHost(_ host: HostEntry) {
        if let index = hosts.firstIndex(where: { $0.id == host.id }) {
            hosts[index] = host
            saveHosts()
        }
    }

    // MARK: - 桌面操作

    func addDesk(_ desk: Desk) {
        desks.append(desk)
        saveDesks()
    }

    func updateDesk(_ desk: Desk) {
        if let index = desks.firstIndex(where: { $0.id == desk.id }) {
            desks[index] = desk
            saveDesks()
        }
    }

    func removeDesk(id: UUID) {
        desks.removeAll { $0.id == id }
        saveDesks()
    }
}
