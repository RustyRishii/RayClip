import Foundation
import AppKit

/// The credentials that identify and secure a paired room.
/// `roomKey` is the base64url AES-256 key shared with the peer device.
struct Pairing: Codable {
    let roomId: String
    let roomKey: String
    let roomToken: String
    var peerDeviceName: String
}

/// Persists the pairing secret in the Keychain and the (non-secret) device
/// identity in UserDefaults.
enum PairStore {
    private static let account = "rayclip.pairing"

    static func load() -> Pairing? {
        guard let data = Keychain.load(account: account) else { return nil }
        return try? JSONDecoder().decode(Pairing.self, from: data)
    }

    static func save(_ pairing: Pairing) {
        guard let data = try? JSONEncoder().encode(pairing) else { return }
        Keychain.save(data, account: account)
    }

    static func clear() {
        Keychain.delete(account: account)
    }

    /// Stable per-install identifier used for echo-suppression.
    static var deviceId: String {
        if let id = UserDefaults.standard.string(forKey: "deviceId"), !id.isEmpty { return id }
        let id = "mac-" + UUID().uuidString.prefix(8).lowercased()
        UserDefaults.standard.set(id, forKey: "deviceId")
        return id
    }

    /// Human-friendly name shown on the peer ("from Kevin's Mac").
    static var deviceName: String {
        get {
            let saved = UserDefaults.standard.string(forKey: "deviceName") ?? ""
            return saved.isEmpty ? (Host.current().localizedName ?? "Mac") : saved
        }
        set { UserDefaults.standard.set(newValue, forKey: "deviceName") }
    }
}
