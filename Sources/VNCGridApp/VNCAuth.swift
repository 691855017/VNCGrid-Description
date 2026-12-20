import Foundation
import CommonCrypto

/// VNC Authentication（RFB security type 2）：
/// 服务器发 16 字节 challenge；客户端把密码（≤8 字节，逐位反转）作为 DES key，
/// 用 ECB 模式加密 challenge，回传 16 字节。
enum VNCAuth {
    static func encrypt(challenge: Data, password: String) -> Data? {
        guard challenge.count == 16 else { return nil }

        var key = [UInt8](repeating: 0, count: 8)
        let passwordBytes = Array(password.utf8)
        for i in 0..<min(8, passwordBytes.count) {
            key[i] = reverseBits(passwordBytes[i])
        }

        var output = Data()
        for block in 0..<2 {
            let offset = block * 8
            var inputBlock = [UInt8](repeating: 0, count: 8)
            for i in 0..<8 {
                inputBlock[i] = challenge[challenge.startIndex + offset + i]
            }
            guard let encrypted = desEncrypt(block: inputBlock, key: key) else { return nil }
            output.append(contentsOf: encrypted)
        }
        return output
    }

    private static func reverseBits(_ byte: UInt8) -> UInt8 {
        var b = byte
        b = ((b & 0xf0) >> 4) | ((b & 0x0f) << 4)
        b = ((b & 0xcc) >> 2) | ((b & 0x33) << 2)
        b = ((b & 0xaa) >> 1) | ((b & 0x55) << 1)
        return b
    }

    private static func desEncrypt(block: [UInt8], key: [UInt8]) -> [UInt8]? {
        var out = [UInt8](repeating: 0, count: 8)
        var outLength: size_t = 0
        // 在闭包外取值，避免闭包内同时读写 out 触发 Swift 独占访问冲突
        let outCount = out.count
        let status = key.withUnsafeBytes { keyPtr in
            block.withUnsafeBytes { dataPtr in
                out.withUnsafeMutableBytes { outPtr in
                    CCCrypt(
                        CCOperation(kCCEncrypt),
                        CCAlgorithm(kCCAlgorithmDES),
                        CCOptions(kCCOptionECBMode),
                        keyPtr.baseAddress, kCCKeySizeDES,
                        nil,
                        dataPtr.baseAddress, block.count,
                        outPtr.baseAddress, outCount,
                        &outLength
                    )
                }
            }
        }
        guard status == kCCSuccess, outLength == 8 else { return nil }
        return out
    }
}
