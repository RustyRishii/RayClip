import Foundation
import AppKit

/// The credentials that identify and secure a paired room.
/// `roomKey` is the base64url AES-256 key shared with the peer device.
struct Pairing: Codable {
    let roomId: String
    let roomKey: String
    let roomToken: String
    var peerDeviceName: String
    /// True when more than one Mac (e.g. a work and a personal macOS user)
    /// shares this room. Controls whether "Remove this Mac" is offered next to
    /// "Unpair all devices". Optional so older pairing files still decode.
    var sharedWithOtherMacs: Bool? = nil

    var isShared: Bool { sharedWithOtherMacs == true }
}

/// Persists the pairing locally without touching Keychain so first-run and
/// tester builds do not show a scary Keychain access prompt.
enum PairStore {
    private static let appSupportFolder = "Rayclip"
    private static let legacyAppSupportFolder = "RayClip"
    private static let pairingFileName = "pairing.json"
    static let maxDeviceNameLength = 20

    static func load() -> Pairing? {
        if let pairing = loadPairing(from: pairingFileURL()) {
            return pairing
        }
        if let pairing = loadPairing(from: legacyPairingFileURL()) {
            save(pairing)
            return pairing
        }
        return nil
    }

    static func save(_ pairing: Pairing) {
        guard let url = pairingFileURL(createDirectory: true),
              let data = try? JSONEncoder().encode(pairing) else { return }
        do {
            try data.write(to: url, options: [.atomic])
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            NSLog("Rayclip: could not save pairing: \(error.localizedDescription)")
        }
    }

    static func updatePeerDeviceName(_ name: String) {
        guard var pairing = load() else { return }
        let clean = sanitizedDeviceName(name)
        guard !clean.isEmpty, clean != pairing.peerDeviceName else { return }
        pairing.peerDeviceName = clean
        save(pairing)
    }

    /// Mark the stored pairing as shared with another Mac. Returns the updated
    /// pairing (or nil when nothing is stored).
    @discardableResult
    static func markShared() -> Pairing? {
        guard var pairing = load() else { return nil }
        guard !pairing.isShared else { return pairing }
        pairing.sharedWithOtherMacs = true
        save(pairing)
        return pairing
    }

    /// Device ids are prefixed by platform ("mac-…", "android-…"). Anything
    /// Mac-shaped that isn't us is another Mac sharing the room.
    static func isOtherMacDevice(_ deviceId: String?) -> Bool {
        guard let id = deviceId?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !id.isEmpty, id != self.deviceId.lowercased() else { return false }
        return id.hasPrefix("mac-")
    }

    static func clear() {
        [pairingFileURL(), legacyPairingFileURL()].compactMap { $0 }.forEach {
            try? FileManager.default.removeItem(at: $0)
        }
    }

    private static func pairingFileURL(createDirectory: Bool = false) -> URL? {
        storeFileURL(folder: appSupportFolder, createDirectory: createDirectory)
    }

    private static func legacyPairingFileURL() -> URL? {
        storeFileURL(folder: legacyAppSupportFolder)
    }

    private static func loadPairing(from url: URL?) -> Pairing? {
        guard let url,
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Pairing.self, from: data)
    }

    private static func storeFileURL(folder: String, createDirectory: Bool = false) -> URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(folder, isDirectory: true) else {
            return nil
        }
        if createDirectory {
            do {
                try FileManager.default.createDirectory(
                    at: dir,
                    withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
                try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
            } catch {
                NSLog("Rayclip: could not prepare pairing store: \(error.localizedDescription)")
                return nil
            }
        }
        return dir.appendingPathComponent(pairingFileName, isDirectory: false)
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
        set { UserDefaults.standard.set(sanitizedDeviceName(newValue), forKey: "deviceName") }
    }

    static func sanitizedDeviceName(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = Host.current().localizedName ?? "Mac"
        let clean = trimmed.isEmpty ? fallback : trimmed
        return String(clean.prefix(maxDeviceNameLength))
    }
}
