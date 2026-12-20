import Foundation

// MARK: - RFB 协议常量

public enum RFBEncoding: Int32 {
    case raw = 0
    case copyRect = 1
    case rre = 2
    case hextile = 5
    case zrle = 16
    case cursor = -239
    case desktopSize = -223
}

public enum RFBServerMessage: UInt8 {
    case framebufferUpdate = 0
    case setColourMapEntries = 1
    case bell = 2
    case serverCutText = 3
}

public enum RFBClientMessage: UInt8 {
    case setPixelFormat = 0
    case setEncodings = 2
    case framebufferUpdateRequest = 3
    case keyEvent = 4
    case pointerEvent = 5
    case clientCutText = 6
}

public enum RFBSecurityType: UInt8 {
    case invalid = 0
    case none = 1
    case vncAuthentication = 2
}

/// 像素格式：BGRA32，小端。这是解码 Raw 编码时服务器使用的格式。
public struct PixelFormat: Sendable {
    public var bitsPerPixel: UInt8 = 32
    public var depth: UInt8 = 24
    public var bigEndian: UInt8 = 0
    public var trueColour: UInt8 = 1
    public var redMax: UInt16 = 255
    public var greenMax: UInt16 = 255
    public var blueMax: UInt16 = 255
    public var redShift: UInt8 = 16
    public var greenShift: UInt8 = 8
    public var blueShift: UInt8 = 0

    public init() {}

    /// 16 字节的 wire 表示。
    public func bytes() -> Data {
        var data = Data()
        data.append(bitsPerPixel)
        data.append(depth)
        data.append(bigEndian)
        data.append(trueColour)
        data.appendUInt16BE(redMax)
        data.appendUInt16BE(greenMax)
        data.appendUInt16BE(blueMax)
        data.append(redShift)
        data.append(greenShift)
        data.append(blueShift)
        data.append(contentsOf: [0, 0, 0]) // padding
        return data
    }
}

public struct RFBRect: Sendable {
    public var x: UInt16
    public var y: UInt16
    public var width: UInt16
    public var height: UInt16
    public var encoding: Int32

    public init(x: UInt16, y: UInt16, width: UInt16, height: UInt16, encoding: Int32) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.encoding = encoding
    }
}

// MARK: - Data 大端读写工具

public extension Data {
    mutating func appendUInt16BE(_ value: UInt16) {
        var big = value.bigEndian
        append(Data(bytes: &big, count: 2))
    }

    mutating func appendUInt32BE(_ value: UInt32) {
        var big = value.bigEndian
        append(Data(bytes: &big, count: 4))
    }

    mutating func appendInt32BE(_ value: Int32) {
        appendUInt32BE(UInt32(bitPattern: value))
    }

    func uint16BE(at offset: Int) -> UInt16 {
        UInt16(self[offset]) << 8 | UInt16(self[offset + 1])
    }

    func uint32BE(at offset: Int) -> UInt32 {
        UInt32(self[offset]) << 24 | UInt32(self[offset + 1]) << 16 |
        UInt32(self[offset + 2]) << 8 | UInt32(self[offset + 3])
    }

    func int32BE(at offset: Int) -> Int32 {
        Int32(bitPattern: uint32BE(at: offset))
    }
}
