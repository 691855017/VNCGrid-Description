import Foundation

/// 一个 VNC 目标主机条目。Codable 持久化用。
public struct HostEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var host: String
    public var port: UInt16
    public var enabled: Bool
    /// 登录账号（部分服务端用作标识；RFB 3.8 标准认证只用 password）
    public var username: String
    /// VNC 认证密码（最多 8 字节，RFB 3.8 限制）。连接前注入。
    public var password: String

    public init(
        id: UUID = UUID(),
        name: String = "",
        host: String,
        port: UInt16 = 5900,
        enabled: Bool = true,
        username: String = "",
        password: String = ""
    ) {
        self.id = id
        self.name = name.isEmpty ? host : name
        self.host = host
        self.port = port
        self.enabled = enabled
        self.username = username
        self.password = password
    }

    /// 兼容旧版持久化的 JSON（缺 username/password 字段时按空串处理）。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        host = try c.decode(String.self, forKey: .host)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? host
        port = try c.decodeIfPresent(UInt16.self, forKey: .port) ?? 5900
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? ""
        password = try c.decodeIfPresent(String.self, forKey: .password) ?? ""
    }

    public var endpoint: String { "\(host):\(port)" }

    // MARK: - 解析（原有格式，保持不变）

    /// 支持：host / host:port / name, host:port / name, host, port
    public static func parse(line raw: String) -> HostEntry? {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !line.hasPrefix("#") else { return nil }

        let parts = line.split(separator: ",", maxSplits: 3, omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }

        if parts.count == 1 {
            let (h, p) = parseHostPort(parts[0])
            return HostEntry(host: h, port: p)
        }
        if parts.count == 2 {
            let firstHasPort = parts[0].contains(":")
            if firstHasPort {
                let (h, p) = parseHostPort(parts[0])
                return HostEntry(name: parts[1].isEmpty ? h : parts[1], host: h, port: p)
            } else {
                let (h, p) = parseHostPort(parts[1])
                return HostEntry(name: parts[0], host: h, port: p)
            }
        }
        if parts.count >= 3 {
            let (h, p) = parseHostPort(parts[1])
            let port = parts[2].isEmpty ? p : (UInt16(parts[2]) ?? p)
            return HostEntry(name: parts[0], host: h, port: port)
        }
        return nil
    }

    /// 批量解析多行文本，自动去重（按 host:port）。
    public static func parse(text: String) -> [HostEntry] {
        var seen = Set<String>()
        var result: [HostEntry] = []
        for line in text.split(whereSeparator: \.isNewline) {
            guard let e = parse(line: String(line)) else { continue }
            if seen.insert(e.endpoint).inserted {
                result.append(e)
            }
        }
        return result
    }

    // MARK: - 解析（带账号密码，新增）

    /// 解析一行带凭据的主机配置。支持格式（逗号分隔）：
    ///   ip
    ///   ip:port
    ///   ip:port, 账号, 密码
    ///   ip:port, 账号, 密码, 名称
    ///   ip, port, 账号, 密码, 名称
    /// 规则：第一段为 host[:port]；若紧接的一段是纯数字则作为端口；其后依次是账号、密码、名称。
    public static func parseWithCredentials(line raw: String) -> HostEntry? {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !line.hasPrefix("#") else { return nil }

        var parts = line.split(separator: ",", omittingEmptySubsequences: false)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
        guard let first = parts.first, !first.isEmpty else { return nil }

        var (host, port) = parseHostPort(first)
        parts.removeFirst()
        if let next = parts.first, let p = UInt16(next), p > 0 {
            port = p
            parts.removeFirst()
        }

        let username = parts.indices.contains(0) ? parts[0] : ""
        let password = parts.indices.contains(1) ? parts[1] : ""
        let name = parts.indices.contains(2) ? parts[2] : ""

        return HostEntry(name: name, host: host, port: port, username: username, password: password)
    }

    /// 批量解析带凭据的多行文本，按 host:port 去重。
    public static func parseWithCredentials(text: String) -> [HostEntry] {
        var seen = Set<String>()
        var result: [HostEntry] = []
        for line in text.split(whereSeparator: \.isNewline) {
            guard let e = parseWithCredentials(line: String(line)) else { continue }
            if seen.insert(e.endpoint).inserted {
                result.append(e)
            }
        }
        return result
    }

    /// 该函数对任何输入都有返回值（无端口时用默认 5900），故返回非可选元组。
    private static func parseHostPort(_ s: String) -> (String, UInt16) {
        if let colon = s.lastIndex(of: ":"),
           let p = UInt16(s[s.index(after: colon)...]), p > 0 {
            return (String(s[..<colon]), p)
        }
        return (s, 5900)
    }
}
