import Foundation

/// 窗口在 macOS Spaces（虚拟桌面）中的归属策略。
/// - activeSpace：窗口只在创建时的桌面显示（跟随当前桌面）
/// - allSpaces：窗口出现在所有桌面上
///
/// 说明：AppKit 公开 API 无法直接把已存在的窗口投放到"指定的第 N 个桌面"。
/// 本工具的做法是：打开桌面时先用 AppleScript 切到目标 Space，再创建窗口，
/// 窗口因此落在创建时所在的桌面。targetSpace 指定目标序号，spacePolicy 决定
/// 窗口创建后的可见范围（是否跨桌面显示）。
public enum DeskSpacePolicy: String, Codable, CaseIterable, Sendable {
    case activeSpace = "当前桌面"
    case allSpaces = "所有桌面"
}

/// 合法的目标桌面序号范围（macOS 通过 Ctrl+1…9 切换前 9 个桌面）。
public enum SpaceNumber {
    public static let min = 1
    public static let max = 9

    /// 把任意输入规范到 1...9；0 或越界值返回 nil（表示不指定目标桌面）。
    public static func normalize(_ value: Int) -> Int? {
        (min...max).contains(value) ? value : nil
    }
}

/// 一个"桌面配置"：一组指定 IP（含账号密码）+ 排列方式。
/// 打开桌面 = 批量连接这组 IP 并按配置排列；关闭桌面 = 关闭该组全部窗口。
public struct Desk: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var hosts: [HostEntry]
    public var arrangeMode: ArrangeMode
    public var spacing: Double
    public var targetAspect: Double
    public var spacePolicy: DeskSpacePolicy
    /// 目标 macOS 桌面序号（1...9）。nil 表示不切换，在当前桌面打开。
    public var targetSpace: Int?

    public init(
        id: UUID = UUID(),
        name: String,
        hosts: [HostEntry] = [],
        arrangeMode: ArrangeMode = .autoGrid,
        spacing: Double = 12,
        targetAspect: Double = 16.0 / 10.0,
        spacePolicy: DeskSpacePolicy = .activeSpace,
        targetSpace: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.hosts = hosts
        self.arrangeMode = arrangeMode
        self.spacing = spacing
        self.targetAspect = targetAspect
        self.spacePolicy = spacePolicy
        self.targetSpace = SpaceNumber.normalize(targetSpace ?? 0)
    }

    /// 兼容旧数据（缺 spacePolicy 时默认当前桌面）。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "未命名桌面"
        hosts = try c.decodeIfPresent([HostEntry].self, forKey: .hosts) ?? []
        arrangeMode = try c.decodeIfPresent(ArrangeMode.self, forKey: .arrangeMode) ?? .autoGrid
        spacing = try c.decodeIfPresent(Double.self, forKey: .spacing) ?? 12
        targetAspect = try c.decodeIfPresent(Double.self, forKey: .targetAspect) ?? 1.6
        spacePolicy = try c.decodeIfPresent(DeskSpacePolicy.self, forKey: .spacePolicy) ?? .activeSpace
        targetSpace = SpaceNumber.normalize(try c.decodeIfPresent(Int.self, forKey: .targetSpace) ?? 0)
    }

    /// 按 endpoint 去重后的主机列表（桌面内不允许重复 IP）。
    public var uniqueHosts: [HostEntry] {
        var seen = Set<String>()
        return hosts.filter { seen.insert($0.endpoint).inserted }
    }
}
