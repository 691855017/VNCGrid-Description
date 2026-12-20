import Foundation
import Network
import VNCGridCore

/// 单条 VNC(RFB 3.8) 连接。负责握手、认证、帧缓冲解码与输入回传。
/// 网络回调在私有串行队列上执行，UI 回调统一切回主线程。
final class VNCConnection {

    enum State: Sendable {
        case connecting
        case connected
        case disconnected(reason: String)
    }

    // UI 回调（主线程）
    var onStateChange: ((State) -> Void)?
    var onConnected: ((_ width: Int, _ height: Int, _ name: String) -> Void)?
    var onFramebuffer: ((_ buffer: UnsafePointer<UInt8>, _ width: Int, _ height: Int) -> Void)?
    var onBell: (() -> Void)?
    var onClipboard: ((String) -> Void)?

    let host: HostEntry

    private var connection: NWConnection?
    private let queue = DispatchQueue(label: "vncgrid.connection", qos: .userInitiated)
    private var buffer = Data()
    private var framebuffer: UnsafeMutablePointer<UInt8>?
    private var fbWidth = 0
    private var fbHeight = 0
    private var isConnected = false
    private var ended = false

    init(host: HostEntry) {
        self.host = host
    }

    deinit {
        framebuffer?.deallocate()
    }

    // MARK: - 生命周期

    func connect() {
        let endpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host(host.host),
            port: NWEndpoint.Port(rawValue: host.port)!
        )
        let connection = NWConnection(to: endpoint, using: .tcp)
        self.connection = connection
        emitState(.connecting)

        connection.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                self.readProtocolVersion()
            case .failed(let error):
                self.finish("连接失败：\(error.localizedDescription)")
            case .cancelled:
                self.finish("连接已取消")
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    func disconnect(_ reason: String = "已断开") {
        guard !ended else { return }
        ended = true
        isConnected = false
        connection?.cancel()
        connection = nil
        emitState(.disconnected(reason: reason))
    }

    private func finish(_ reason: String) {
        guard !ended else { return }
        ended = true
        isConnected = false
        connection?.cancel()
        connection = nil
        emitState(.disconnected(reason: reason))
    }

    private func emitState(_ state: State) {
        DispatchQueue.main.async { [weak self] in
            self?.onStateChange?(state)
        }
    }

    // MARK: - 握手

    private func readProtocolVersion() {
        readExact(12) { [weak self] data in
            guard let self = self else { return }
            guard let version = String(data: data, encoding: .ascii),
                  version.hasPrefix("RFB ") else {
                self.finish("协议版本无效")
                return
            }
            self.send(Data("RFB 003.008\n".utf8)) { [weak self] in
                self?.readSecurityTypes()
            }
        }
    }

    private func readSecurityTypes() {
        readExact(1) { [weak self] data in
            guard let self = self else { return }
            let count = Int(data[data.startIndex])
            if count == 0 {
                self.readFailureReason()
                return
            }
            self.readExact(count) { [weak self] types in
                guard let self = self else { return }
                // compactMap 得到非可选数组，避免 .none 被推断为 Optional.none
                let available = types.compactMap { RFBSecurityType(rawValue: $0) }
                if available.contains(.vncAuthentication) {
                    self.send(Data([RFBSecurityType.vncAuthentication.rawValue])) { [weak self] in
                        self?.performVNCAuth()
                    }
                } else if available.contains(RFBSecurityType.none) {
                    self.send(Data([RFBSecurityType.none.rawValue])) { [weak self] in
                        self?.readSecurityResult()
                    }
                } else {
                    self.finish("服务器不支持的认证方式")
                }
            }
        }
    }

    private func performVNCAuth() {
        readExact(16) { [weak self] challenge in
            guard let self = self else { return }
            guard let response = VNCAuth.encrypt(challenge: challenge, password: self.host.password) else {
                self.finish("认证加密失败")
                return
            }
            self.send(response) { [weak self] in
                self?.readSecurityResult()
            }
        }
    }

    private func readSecurityResult() {
        readExact(4) { [weak self] data in
            guard let self = self else { return }
            if data.uint32BE(at: data.startIndex) == 0 {
                self.sendClientInit()
            } else {
                self.readFailureReason()
            }
        }
    }

    private func readFailureReason() {
        readExact(4) { [weak self] data in
            guard let self = self else { return }
            let length = Int(data.uint32BE(at: data.startIndex))
            guard length > 0, length < 1024 * 1024 else {
                self.finish("认证失败（无详细信息）")
                return
            }
            self.readExact(length) { [weak self] messageData in
                guard let self = self else { return }
                let message = String(data: messageData, encoding: .utf8) ?? "未知错误"
                self.finish("认证失败：\(message)")
            }
        }
    }

    private func sendClientInit() {
        send(Data([1])) { [weak self] in // shared = 1
            self?.readServerInit()
        }
    }

    private func readServerInit() {
        readExact(24) { [weak self] data in
            guard let self = self else { return }
            self.fbWidth = Int(data.uint16BE(at: data.startIndex))
            self.fbHeight = Int(data.uint16BE(at: data.startIndex + 2))
            let nameLength = Int(data.uint32BE(at: data.startIndex + 20))
            guard self.fbWidth > 0, self.fbHeight > 0,
                  self.fbWidth <= 16384, self.fbHeight <= 16384,
                  nameLength < 1024 * 1024 else {
                self.finish("服务器帧缓冲参数无效")
                return
            }
            self.readExact(nameLength) { [weak self] nameData in
                guard let self = self else { return }
                let name = String(data: nameData, encoding: .utf8) ?? "VNC Server"
                self.allocateFramebuffer()
                self.isConnected = true
                self.sendPixelFormat()
                self.sendEncodings()

                // 支持的编码：CopyRect / Raw / DesktopSize 伪编码
                self.requestFullUpdate()
                self.readServerMessage()

                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.onConnected?(self.fbWidth, self.fbHeight, name)
                    self.onStateChange?(.connected)
                }
            }
        }
    }

    private func allocateFramebuffer() {
        framebuffer?.deallocate()
        let size = fbWidth * fbHeight * 4
        framebuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        framebuffer?.initialize(repeating: 0, count: size)
    }

    // MARK: - 客户端消息

    private func sendPixelFormat() {
        var message = Data()
        message.append(RFBClientMessage.setPixelFormat.rawValue)
        message.append(contentsOf: [0, 0, 0]) // padding
        message.append(PixelFormat().bytes())
        send(message)
    }

    private func sendEncodings() {
        let encodings: [RFBEncoding] = [.copyRect, .raw, .desktopSize]
        var message = Data()
        message.append(RFBClientMessage.setEncodings.rawValue)
        message.append(0) // padding
        message.appendUInt16BE(UInt16(encodings.count))
        for encoding in encodings {
            message.appendInt32BE(encoding.rawValue)
        }
        send(message)
    }

    func requestFullUpdate() {
        requestUpdate(incremental: false, x: 0, y: 0,
                      width: UInt16(fbWidth), height: UInt16(fbHeight))
    }

    func requestUpdate(incremental: Bool, x: UInt16, y: UInt16, width: UInt16, height: UInt16) {
        guard isConnected else { return }
        var message = Data()
        message.append(RFBClientMessage.framebufferUpdateRequest.rawValue)
        message.append(incremental ? 1 : 0)
        message.appendUInt16BE(x)
        message.appendUInt16BE(y)
        message.appendUInt16BE(width)
        message.appendUInt16BE(height)
        send(message)
    }

    func sendKeyEvent(down: Bool, key: UInt32) {
        guard isConnected else { return }
        var message = Data()
        message.append(RFBClientMessage.keyEvent.rawValue)
        message.append(down ? 1 : 0)
        message.append(contentsOf: [0, 0]) // padding
        message.appendUInt32BE(key)
        send(message)
    }

    func sendPointerEvent(buttonMask: UInt8, x: UInt16, y: UInt16) {
        guard isConnected else { return }
        var message = Data()
        message.append(RFBClientMessage.pointerEvent.rawValue)
        message.append(buttonMask)
        message.appendUInt16BE(x)
        message.appendUInt16BE(y)
        send(message)
    }

    func sendClipboard(_ text: String) {
        guard isConnected else { return }
        let textData = Data(text.utf8)
        var message = Data()
        message.append(RFBClientMessage.clientCutText.rawValue)
        message.append(contentsOf: [0, 0, 0]) // padding
        message.appendUInt32BE(UInt32(textData.count))
        message.append(textData)
        send(message)
    }

    // MARK: - 服务器消息

    private func readServerMessage() {
        readExact(1) { [weak self] data in
            guard let self = self, self.isConnected, !self.ended else { return }
            guard let type = RFBServerMessage(rawValue: data[data.startIndex]) else {
                self.finish("未知的服务器消息类型")
                return
            }
            switch type {
            case .framebufferUpdate:
                self.handleFramebufferUpdate()
            case .setColourMapEntries:
                self.handleColourMap()
            case .bell:
                DispatchQueue.main.async { self.onBell?() }
                self.readServerMessage()
            case .serverCutText:
                self.handleServerCutText()
            }
        }
    }

    private func handleFramebufferUpdate() {
        readExact(3) { [weak self] data in
            guard let self = self else { return }
            let count = Int(data.uint16BE(at: data.startIndex + 1))
            self.readRectangles(remaining: count)
        }
    }

    private func readRectangles(remaining: Int) {
        guard remaining > 0 else {
            if let fb = framebuffer {
                let width = fbWidth
                let height = fbHeight
                DispatchQueue.main.async { [weak self] in
                    self?.onFramebuffer?(fb, width, height)
                }
            }
            requestUpdate(incremental: true, x: 0, y: 0,
                          width: UInt16(fbWidth), height: UInt16(fbHeight))
            readServerMessage()
            return
        }

        readExact(12) { [weak self] header in
            guard let self = self else { return }
            let rect = RFBRect(
                x: header.uint16BE(at: header.startIndex),
                y: header.uint16BE(at: header.startIndex + 2),
                width: header.uint16BE(at: header.startIndex + 4),
                height: header.uint16BE(at: header.startIndex + 6),
                encoding: header.int32BE(at: header.startIndex + 8)
            )
            switch rect.encoding {
            case RFBEncoding.raw.rawValue:
                self.handleRawRect(rect: rect, remaining: remaining)
            case RFBEncoding.copyRect.rawValue:
                self.handleCopyRect(rect: rect, remaining: remaining)
            case RFBEncoding.desktopSize.rawValue:
                self.fbWidth = Int(rect.width)
                self.fbHeight = Int(rect.height)
                self.allocateFramebuffer()
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.onConnected?(self.fbWidth, self.fbHeight, self.host.name)
                }
                self.requestFullUpdate()
                self.readRectangles(remaining: remaining - 1)
            default:
                self.finish("不支持的编码：\(rect.encoding)")
            }
        }
    }

    private func handleRawRect(rect: RFBRect, remaining: Int) {
        let w = Int(rect.width)
        let h = Int(rect.height)
        let byteCount = w * h * 4
        guard byteCount > 0, byteCount < 512 * 1024 * 1024 else {
            self.finish("矩形尺寸异常")
            return
        }
        readExact(byteCount) { [weak self] pixelData in
            guard let self = self, let fb = self.framebuffer else { return }
            let rx = Int(rect.x)
            let ry = Int(rect.y)
            pixelData.withUnsafeBytes { rawBuffer in
                guard let source = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
                for row in 0..<h {
                    let dstY = ry + row
                    guard dstY >= 0, dstY < self.fbHeight else { continue }
                    for col in 0..<w {
                        let dstX = rx + col
                        guard dstX >= 0, dstX < self.fbWidth else { continue }
                        let src = (row * w + col) * 4
                        // 服务器按 BGRA32 发送；转成 RGBA 存到 framebuffer
                        let b = source[src]
                        let g = source[src + 1]
                        let r = source[src + 2]
                        let dst = (dstY * self.fbWidth + dstX) * 4
                        fb[dst] = r
                        fb[dst + 1] = g
                        fb[dst + 2] = b
                        fb[dst + 3] = 255
                    }
                }
            }
            self.readRectangles(remaining: remaining - 1)
        }
    }

    private func handleCopyRect(rect: RFBRect, remaining: Int) {
        readExact(4) { [weak self] data in
            guard let self = self, let fb = self.framebuffer else { return }
            let srcX = Int(data.uint16BE(at: data.startIndex))
            let srcY = Int(data.uint16BE(at: data.startIndex + 2))
            let w = Int(rect.width)
            let h = Int(rect.height)
            let dstX = Int(rect.x)
            let dstY = Int(rect.y)

            // 用临时缓冲处理重叠区域
            let temp = UnsafeMutablePointer<UInt8>.allocate(capacity: w * h * 4)
            defer { temp.deallocate() }
            for row in 0..<h {
                let sy = srcY + row
                guard sy >= 0, sy < self.fbHeight else { continue }
                let srcOffset = (sy * self.fbWidth + srcX) * 4
                temp.advanced(by: row * w * 4).update(from: fb.advanced(by: srcOffset), count: w * 4)
            }
            for row in 0..<h {
                let dy = dstY + row
                guard dy >= 0, dy < self.fbHeight else { continue }
                let dstOffset = (dy * self.fbWidth + dstX) * 4
                fb.advanced(by: dstOffset).update(from: temp.advanced(by: row * w * 4), count: w * 4)
            }
            self.readRectangles(remaining: remaining - 1)
        }
    }

    private func handleColourMap() {
        readExact(5) { [weak self] data in
            guard let self = self else { return }
            let count = Int(data.uint16BE(at: data.startIndex + 3))
            self.readExact(count * 6) { [weak self] _ in
                self?.readServerMessage()
            }
        }
    }

    private func handleServerCutText() {
        readExact(7) { [weak self] data in
            guard let self = self else { return }
            let length = Int(data.uint32BE(at: data.startIndex + 3))
            guard length > 0, length < 1024 * 1024 else {
                self.readServerMessage()
                return
            }
            self.readExact(length) { [weak self] textData in
                guard let self = self else { return }
                if let text = String(data: textData, encoding: .utf8) {
                    DispatchQueue.main.async { self.onClipboard?(text) }
                }
                self.readServerMessage()
            }
        }
    }

    // MARK: - 网络 I/O

    private func send(_ data: Data, completion: (() -> Void)? = nil) {
        connection?.send(content: data, completion: .contentProcessed { [weak self] error in
            guard let self = self else { return }
            if let error = error {
                self.finish("发送失败：\(error.localizedDescription)")
                return
            }
            completion?()
        })
    }

    /// 精确读取 count 字节（处理 TCP 分包/粘包）。
    private func readExact(_ count: Int, completion: @escaping (Data) -> Void) {
        if buffer.count >= count {
            let result = Data(buffer.prefix(count))
            buffer.removeFirst(count)
            completion(result)
            return
        }
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self = self, !self.ended else { return }
            if let error = error {
                self.finish("读取失败：\(error.localizedDescription)")
                return
            }
            if let data = data, !data.isEmpty {
                self.buffer.append(data)
            }
            if isComplete {
                if self.buffer.count < count {
                    self.finish("连接被服务器关闭")
                    return
                }
            }
            self.readExact(count, completion: completion)
        }
    }
}
