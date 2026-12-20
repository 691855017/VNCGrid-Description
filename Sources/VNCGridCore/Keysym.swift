import Foundation

/// macOS 键码 → X11 keysym 映射（RFB keyEvent 使用 X11 keysym）。
/// 只覆盖常用键，特殊/死键可按同样方式扩展。
public enum Keysym {
    // 控制键
    public static let backSpace: UInt32 = 0xff08
    public static let tab: UInt32 = 0xff09
    public static let `return`: UInt32 = 0xff0d
    public static let escape: UInt32 = 0xff1b
    public static let delete: UInt32 = 0xffff
    public static let home: UInt32 = 0xff50
    public static let leftArrow: UInt32 = 0xff51
    public static let upArrow: UInt32 = 0xff52
    public static let rightArrow: UInt32 = 0xff53
    public static let downArrow: UInt32 = 0xff54
    public static let pageUp: UInt32 = 0xff55
    public static let pageDown: UInt32 = 0xff56
    public static let end: UInt32 = 0xff57
    public static let f1: UInt32 = 0xffbe

    /// 修饰键（RFB 中修饰键也作为普通 keyEvent 发送）。
    public static let shiftLeft: UInt32 = 0xffe1
    public static let shiftRight: UInt32 = 0xffe2
    public static let controlLeft: UInt32 = 0xffe3
    public static let controlRight: UInt32 = 0xffe4
    public static let altLeft: UInt32 = 0xffe9
    public static let altRight: UInt32 = 0xffea
    public static let metaLeft: UInt32 = 0xffe7 // Command
    public static let metaRight: UInt32 = 0xffe8

    /// 常用键码表（macOS virtual keycode → keysym）。
    /// 可打印字符 keysym 等于其 ASCII/Unicode 值。
    private static let table: [UInt16: UInt32] = [
        0: 0x61,   // a
        1: 0x73,   // s
        2: 0x64,   // d
        3: 0x66,   // f
        4: 0x68,   // h
        5: 0x67,   // g
        6: 0x7a,   // z
        7: 0x78,   // x
        8: 0x63,   // c
        9: 0x76,   // v
        11: 0x62,  // b
        12: 0x71,  // q
        13: 0x77,  // w
        14: 0x65,  // e
        15: 0x72,  // r
        16: 0x79,  // y
        17: 0x74,  // t
        18: 0x31,  // 1
        19: 0x32,  // 2
        20: 0x33,  // 3
        21: 0x34,  // 4
        22: 0x36,  // 6
        23: 0x35,  // 5
        24: 0x3d,  // =
        25: 0x39,  // 9
        26: 0x37,  // 7
        27: 0x2d,  // -
        28: 0x38,  // 8
        29: 0x30,  // 0
        30: 0x5d,  // ]
        31: 0x6f,  // o
        32: 0x75,  // u
        33: 0x5b,  // [
        34: 0x69,  // i
        35: 0x70,  // p
        37: 0x6c,  // l
        38: 0x6a,  // j
        39: 0x27,  // '
        40: 0x6b,  // k
        41: 0x3b,  // ;
        42: 0x5c,  // backslash
        43: 0x2c,  // ,
        44: 0x2f,  // /
        45: 0x6e,  // n
        46: 0x6d,  // m
        47: 0x2e,  // .
        48: 0x09,  // Tab
        49: 0x20,  // Space
        50: 0x60,  // `
        51: backSpace,
        53: escape,
        65: 0x2e,  // keypad .
        67: 0x2a,  // keypad *
        69: 0x2b,  // keypad +
        71: 0x0d,  // keypad Enter (clear → return)
        75: 0x2f,  // keypad /
        76: 0x0d,  // keypad Enter
        78: 0x2d,  // keypad -
        81: 0x3d,  // keypad =
        82: 0x30,  // keypad 0
        83: 0x31, 84: 0x32, 85: 0x33, 86: 0x34,
        87: 0x35, 88: 0x36, 89: 0x37, 90: 0x38, 91: 0x39,
        115: home,
        116: pageUp,
        117: delete,
        118: f1 + 4,       // F5
        119: end,
        120: f1 + 5,       // F6
        121: pageDown,
        122: f1 + 6,       // F7
        123: leftArrow,
        124: rightArrow,
        125: downArrow,
        126: upArrow,
    ]

    /// 函数键 F1...F12 的键码（macOS 上不连续，单独处理）。
    public static let functionKeyCodes: [UInt16: UInt32] = [
        122: f1 + 0,
        120: f1 + 1,
        99: f1 + 2,
        118: f1 + 3,
        96: f1 + 4,
        97: f1 + 5,
        98: f1 + 6,
        100: f1 + 7,
        101: f1 + 8,
        109: f1 + 9,
        103: f1 + 10,
        111: f1 + 11,
    ]

    public static func keysym(forKeyCode code: UInt16) -> UInt32? {
        if let f = functionKeyCodes[code] { return f }
        return table[code]
    }

    /// 修饰键：macOS 键码 → keysym（用于 flagsChanged）。
    public static func modifierKeysym(forKeyCode code: UInt16) -> UInt32? {
        switch code {
        case 56: return shiftLeft    // 左 Shift
        case 60: return shiftRight   // 右 Shift
        case 59: return controlLeft  // 左 Control
        case 62: return controlRight // 右 Control
        case 58: return altLeft      // 左 Option
        case 61: return altRight     // 右 Option
        case 55: return metaLeft     // 左 Command
        case 54: return metaRight    // 右 Command
        default: return nil
        }
    }
}
