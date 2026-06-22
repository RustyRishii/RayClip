import Foundation
import CryptoKit

/// AES-256-GCM clip encryption. Wire format and key encoding are pinned by
/// PROTOCOL.md so this interoperates byte-for-byte with the Android app.
///
/// blob = base64( nonce(12) ‖ ciphertext ‖ tag(16) )  == CryptoKit `combined`.
enum RayClipCrypto {
    static func encrypt(_ text: String, keyBase64url: String) -> String? {
        encryptData(Data(text.utf8), keyBase64url: keyBase64url)
    }

    static func encryptData(_ data: Data, keyBase64url: String) -> String? {
        encryptCombinedData(data, keyBase64url: keyBase64url)?.base64EncodedString()
    }

    static func encryptCombinedData(_ data: Data, keyBase64url: String) -> Data? {
        guard let keyData = base64urlDecode(keyBase64url), keyData.count == 32 else { return nil }
        let key = SymmetricKey(data: keyData)
        guard let sealed = try? AES.GCM.seal(data, using: key),
              let combined = sealed.combined else { return nil }
        return combined
    }

    static func decrypt(_ blobBase64: String, keyBase64url: String) -> String? {
        guard let plain = decryptToData(blobBase64, keyBase64url: keyBase64url) else { return nil }
        return String(data: plain, encoding: .utf8)
    }

    /// Decrypt to raw bytes (e.g. a received image).
    static func decryptToData(_ blobBase64: String, keyBase64url: String) -> Data? {
        guard let combined = Data(base64Encoded: blobBase64) else { return nil }
        return decryptCombinedData(combined, keyBase64url: keyBase64url)
    }

    static func decryptCombinedData(_ combined: Data, keyBase64url: String) -> Data? {
        guard let keyData = base64urlDecode(keyBase64url), keyData.count == 32,
              let box = try? AES.GCM.SealedBox(combined: combined),
              let plain = try? AES.GCM.open(box, using: key(keyData)) else { return nil }
        return plain
    }

    static func fileTransferAuth(roomId: String, sourceDeviceId: String, sourceDeviceName: String,
                                 fileCount: Int, totalBytes: Int64, keyBase64url: String) -> String? {
        guard let keyData = base64urlDecode(keyBase64url), keyData.count == 32 else { return nil }
        let payload = [
            "rayclip-file-v1", roomId, sourceDeviceId, sourceDeviceName,
            String(fileCount), String(totalBytes)
        ].joined(separator: "\u{0}")
        let mac = HMAC<SHA256>.authenticationCode(
            for: Data(payload.utf8),
            using: SymmetricKey(data: keyData)
        )
        return Data(mac).base64EncodedString()
    }

    private static func key(_ data: Data) -> SymmetricKey { SymmetricKey(data: data) }

    static func base64urlDecode(_ s: String) -> Data? {
        var str = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while str.count % 4 != 0 { str += "=" }
        return Data(base64Encoded: str)
    }
}
