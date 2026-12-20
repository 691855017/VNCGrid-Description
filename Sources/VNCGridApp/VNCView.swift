import AppKit
import CoreGraphics
import VNCGridCore

/// 显示远端帧缓冲并把本地鼠标/键盘事件回传到 VNC 连接的 NSView。
final class VNCView: NSView {

    weak var connection: VNCConnection?

    private var image: CGImage?
    private var remoteWidth: Int = 0
    private var remoteHeight: Int = 0
    private var buttonMask: UInt8 = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.contentsGravity = .resizeAspect
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    // MARK: - 渲染

    /// 从连接回调（主线程）更新画面。
    func updateFramebuffer(_ buffer: UnsafePointer<UInt8>, width: Int, height: Int) {
        remoteWidth = width
        remoteHeight = height

        let byteCount = width * height * 4
        let data = Data(bytes: buffer, count: byteCount)
        guard let provider = CGDataProvider(data: data as CFData) else { return }
        let image = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
        self.image = image
        layer?.contents = image
    }

    /// 计算当前视图的 letterbox 显示区域（保持远端宽高比，居中）。
    private var displayRect: NSRect {
        guard remoteWidth > 0, remoteHeight > 0 else { return bounds }
        let remoteAspect = CGFloat(remoteWidth) / CGFloat(remoteHeight)
        let viewAspect = bounds.width / bounds.height
        if remoteAspect > viewAspect {
            let h = bounds.width / remoteAspect
            return NSRect(x: 0, y: (bounds.height - h) / 2, width: bounds.width, height: h)
        } else {
            let w = bounds.height * remoteAspect
            return NSRect(x: (bounds.width - w) / 2, y: 0, width: w, height: bounds.height)
        }
    }

    /// 把视图坐标换算为远端坐标（原点左上）。
    private func remotePoint(from event: NSEvent) -> (UInt16, UInt16)? {
        guard remoteWidth > 0, remoteHeight > 0 else { return nil }
        let local = convert(event.locationInWindow, from: nil)
        let area = displayRect
        guard area.width > 0, area.height > 0,
              local.x >= area.minX, local.x <= area.maxX,
              local.y >= area.minY, local.y <= area.maxY else { return nil }

        let nx = (local.x - area.minX) / area.width
        let ny = 1.0 - (local.y - area.minY) / area.height // 翻转 Y
        let x = UInt16(max(0, min(Int(nx * CGFloat(remoteWidth)), remoteWidth - 1)))
        let y = UInt16(max(0, min(Int(ny * CGFloat(remoteHeight)), remoteHeight - 1)))
        return (x, y)
    }

    private func sendPointer(_ event: NSEvent) {
        guard let (x, y) = remotePoint(from: event) else { return }
        connection?.sendPointerEvent(buttonMask: buttonMask, x: x, y: y)
    }

    // MARK: - 鼠标事件

    override func mouseDown(with event: NSEvent) {
        buttonMask |= 1
        sendPointer(event)
    }

    override func mouseUp(with event: NSEvent) {
        buttonMask &= ~1
        sendPointer(event)
    }

    override func rightMouseDown(with event: NSEvent) {
        buttonMask |= 2
        sendPointer(event)
    }

    override func rightMouseUp(with event: NSEvent) {
        buttonMask &= ~2
        sendPointer(event)
    }

    override func mouseMoved(with event: NSEvent) { sendPointer(event) }
    override func mouseDragged(with event: NSEvent) { sendPointer(event) }
    override func rightMouseDragged(with event: NSEvent) { sendPointer(event) }

    override func scrollWheel(with event: NSEvent) {
        // RFB 中滚轮通常映射为按钮 4/5（bit 3 / bit 4）
        let delta = event.scrollingDeltaY
        guard delta != 0, let (x, y) = remotePoint(from: event) else { return }
        let bit: UInt8 = delta > 0 ? (1 << 3) : (1 << 4)
        connection?.sendPointerEvent(buttonMask: buttonMask | bit, x: x, y: y)
        connection?.sendPointerEvent(buttonMask: buttonMask, x: x, y: y)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas {
            removeTrackingArea(area)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
    }

    // MARK: - 键盘事件

    override func keyDown(with event: NSEvent) {
        if let keysym = Keysym.keysym(forKeyCode: event.keyCode) {
            connection?.sendKeyEvent(down: true, key: keysym)
            connection?.sendKeyEvent(down: false, key: keysym)
        } else if let character = event.characters?.first,
                  let scalar = character.unicodeScalars.first {
            // 未映射的键：尝试用字符的 Unicode 值
            connection?.sendKeyEvent(down: true, key: scalar.value)
            connection?.sendKeyEvent(down: false, key: scalar.value)
        }
    }

    override func flagsChanged(with event: NSEvent) {
        guard let keysym = Keysym.modifierKeysym(forKeyCode: UInt16(event.keyCode)) else { return }
        let down: Bool
        switch keysym {
        case Keysym.shiftLeft, Keysym.shiftRight:
            down = event.modifierFlags.contains(.shift)
        case Keysym.controlLeft, Keysym.controlRight:
            down = event.modifierFlags.contains(.control)
        case Keysym.altLeft, Keysym.altRight:
            down = event.modifierFlags.contains(.option)
        case Keysym.metaLeft, Keysym.metaRight:
            down = event.modifierFlags.contains(.command)
        default:
            down = event.keyCode == 56 || event.keyCode == 59 || event.keyCode == 58 || event.keyCode == 55
        }
        connection?.sendKeyEvent(down: down, key: keysym)
    }
}
