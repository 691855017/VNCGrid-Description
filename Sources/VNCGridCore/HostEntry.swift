import Foundation

/// 一个 VNC 目标主机条目。Core Data / Codable 持久化用。
public struct HostEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var host: String
    public var port: UInt16
    public var enabled: Bool
    /// VNC 认证密码（最多 8 字节，RFB 3.8 限制）。连接前注入。
    public var password: String

    public init(
        id: UUID = UUID(),
        name: String = "",
        host: String,
        port: UInt16 = 5900,
        enabled: Bool = true,
        password: String = ""
    ) {
        self.id = id
        self.name = name.isEmpty ? host : name
        self.host = host
        self.port = port
        self.enabled = enabled
        self.password = password
    }

    /// 兼容旧版持久化的 hosts.json（无 password 字段时按空串处理）。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        host = try c.decode(String.self, forKey: .host)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? host
        port = try c.decodeIfPresent(UInt16.self, forKey: .port) ?? 5900
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        password = try c.decodeIfPresent(String.self, forKey: .password) ?? ""
    }

    public var endpoint: String { "\(host):\(port)" }

    /// 解析一行文本为 HostEntry。
    /// 支持格式：
    ///   host
    ///   host:port
    ///   name, host, port
    ///   host:port, name
    public static func parse(line raw: String) -> HostEntry? {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !line.hasPrefix("#") else { return nil }

        let parts = line.split(separator: ",", maxSplits: 3, omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }

        // 该函数对任何输入都有返回值（无端口时用默认 5900），故返回非可选元组，
        // 调用方无需解包。原声明为可选类型会导致 4 处编译错误。
        func parseHostPort(_ s: String) -> (String, UInt16) {
            if let colon = s.lastIndex(of: ":"),
               let p = UInt16(s[s.index(after: colon)...]), p > 0 {
                return (String(s[..<colon]), p)
            }
            return (s, 5900)
        }

        if parts.count == 1 {
            let (h, p) = parseHostPort(parts[0])
            return HostEntry(host: h, port: p)
        }
        if parts.count == 2 {
            // "host:port, name" 或 "name, host:port"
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
}
