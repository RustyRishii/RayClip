import Foundation

struct BatteryReading: Codable, Equatable {
    var name: String
    var percent: Int?
    var charging: Bool
    var updatedAt: TimeInterval
}

struct BatterySnapshot: Codable, Equatable {
    var local: BatteryReading
    var peer: BatteryReading
}

enum BatterySnapshotStore {
    static let appGroupIdentifier = "group.com.rayclip.shared"
    static let widgetKind = "RayclipBatteryWidget"

    private static let fileName = "battery-snapshot.json"
    private static let appSupportFolder = "Rayclip"

    static func load() -> BatterySnapshot {
        guard let url = snapshotFileURL(),
              let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(BatterySnapshot.self, from: data) else {
            return defaultSnapshot()
        }
        return snapshot
    }

    static func updateLocal(name: String, percent: Int, charging: Bool) {
        var snapshot = load()
        snapshot.local = BatteryReading(
            name: cleanName(name, fallback: "This Mac"),
            percent: percent.clampedBatteryPercent,
            charging: charging,
            updatedAt: Date().timeIntervalSince1970
        )
        save(snapshot)
    }

    static func updateLocalName(_ name: String) {
        var snapshot = load()
        snapshot.local.name = cleanName(name, fallback: "This Mac")
        save(snapshot)
    }

    static func updatePeerName(_ name: String) {
        var snapshot = load()
        snapshot.peer.name = cleanName(name, fallback: "Phone")
        save(snapshot)
    }

    static func updatePeer(name: String, percent: Int, charging: Bool) {
        var snapshot = load()
        snapshot.peer = BatteryReading(
            name: cleanName(name, fallback: "Phone"),
            percent: percent.clampedBatteryPercent,
            charging: charging,
            updatedAt: Date().timeIntervalSince1970
        )
        save(snapshot)
    }

    static func clearPeer() {
        var snapshot = load()
        snapshot.peer = defaultSnapshot().peer
        save(snapshot)
    }

    private static func save(_ snapshot: BatterySnapshot) {
        guard let url = snapshotFileURL(createDirectory: true),
              let data = try? JSONEncoder().encode(snapshot) else { return }
        do {
            try data.write(to: url, options: [.atomic])
        } catch {
            NSLog("Rayclip: could not save battery snapshot: \(error.localizedDescription)")
        }
    }

    private static func snapshotFileURL(createDirectory: Bool = false) -> URL? {
        if let appGroupURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupIdentifier
        ) {
            return preparedDirectory(appGroupURL, createDirectory: createDirectory)?
                .appendingPathComponent(fileName, isDirectory: false)
        }

        guard let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            return nil
        }
        return preparedDirectory(
            appSupport.appendingPathComponent(appSupportFolder, isDirectory: true),
            createDirectory: createDirectory
        )?.appendingPathComponent(fileName, isDirectory: false)
    }

    private static func preparedDirectory(_ url: URL, createDirectory: Bool) -> URL? {
        guard createDirectory else { return url }
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        } catch {
            NSLog("Rayclip: could not prepare battery snapshot store: \(error.localizedDescription)")
            return nil
        }
    }

    private static func defaultSnapshot() -> BatterySnapshot {
        BatterySnapshot(
            local: BatteryReading(name: "This Mac", percent: nil, charging: false, updatedAt: 0),
            peer: BatteryReading(name: "Phone", percent: nil, charging: false, updatedAt: 0)
        )
    }

    private static func cleanName(_ value: String, fallback: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = trimmed.isEmpty ? fallback : trimmed
        return String(clean.prefix(24))
    }
}

private extension Int {
    var clampedBatteryPercent: Int {
        Swift.min(Swift.max(self, 0), 100)
    }
}
