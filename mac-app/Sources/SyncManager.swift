import Foundation
import AppKit
import CryptoKit
import Network

/// One text clip shown in the menu bar clipboard history.
struct ClipboardHistoryItem: Identifiable, Codable, Equatable {
    enum Source: String, Codable {
        case mac
        case android
    }

    let id: UUID
    let text: String
    let deviceName: String
    let source: Source
    let createdAt: Date
}

/// Orchestrates pairing + encrypted clipboard sync for the Mac.
///
/// - Pairing: 6-digit code (show or enter), brokered by the server.
/// - Send: watch the local pasteboard, AES-GCM encrypt, POST to the room.
/// - Receive: SSE stream of the room → decrypt → write the pasteboard.
final class SyncManager: ObservableObject {
    static let shared = SyncManager()

    // Pairing / status (UI-facing)
    @Published var isPaired = false
    @Published var peerDeviceName = ""
    @Published var displayedCode: String?
    @Published var displayedPairQRValue: String?
    @Published var pairError: String?

    // "Add another Mac" (join this room from another macOS user / Mac)
    @Published var inviteCode: String?
    @Published var inviteError: String?
    @Published var creatingInvite = false
    /// More than one Mac shares this pairing (drives "Remove this Mac").
    @Published var isSharedWithOtherMacs = false
    /// False while another macOS user is on screen (fast user switching). Sync,
    /// the LAN receiver and Bonjour are paused so the phone reaches whichever
    /// Mac user is actually in front of you.
    @Published private(set) var isSessionActive = SyncManager.currentSessionIsOnConsole()

    // Last clip (menu bar panel)
    @Published var lastClipText = ""
    @Published var lastClipDeviceName = ""
    @Published var lastClipDate: Date?
    @Published var syncPathLabel: String?
    @Published var syncPathIsLocal = true
    @Published var syncPathLatencyMs: Int?
    @Published private(set) var clipboardHistory: [ClipboardHistoryItem] = []

    // Pending on-demand image (Android → Mac screenshot). nil when none waiting.
    @Published var pendingImageDeviceName: String?
    @Published var pendingImageDate: Date?
    @Published var fetchingImage = false
    private var localPendingImageData: Data?
    private var localPendingImageContentType = "image/png"
    private var localPendingImageDeviceName: String?

    private let api = RayClipAPI(baseURL: RayClipConfig.serverURL)

    private var pairing: Pairing?
    private var pendingPairing: Pairing?

    private var statusTask: Task<Void, Never>?
    private var inviteTask: Task<Void, Never>?
    private var sseTask: Task<Void, Never>?
    private var batteryReportTimer: Timer?
    private var lastReportedMacBattery: MacBatteryMonitor.Status?
    private var lastSseActivity = Date()

    private let pathMonitor = NWPathMonitor()

    private var lastLocalHash = ""
    private var lastRemoteHash = ""
    private var lastRemoteId = ""
    private var lastRemoteHashDate = Date.distantPast
    private var lastPasteboardChangeCount = NSPasteboard.general.changeCount

    private static let clipboardPollInterval: TimeInterval = 0.12
    private static let clipboardHistoryKey = "clipboardHistory.v1"
    private static let clipboardHistoryLimit = 80

    init() {
        clipboardHistory = Self.loadClipboardHistory()
        if let latest = clipboardHistory.first {
            lastClipText = latest.text
            lastClipDeviceName = latest.deviceName
            lastClipDate = latest.createdAt
        }

        if let p = PairStore.load() {
            pairing = p
            peerDeviceName = p.peerDeviceName
            isPaired = true
            isSharedWithOtherMacs = p.isShared
        }

        // Watch the local clipboard with low latency. We gate on pasteboard
        // changeCount, so the faster cadence does not mean repeated heavy reads.
        Timer.scheduledTimer(withTimeInterval: Self.clipboardPollInterval, repeats: true) { [weak self] _ in
            self?.checkLocalClipboard()
        }
        // Fallback fetch every 10s in case SSE silently drops.
        Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            guard let self, self.pairing != nil, self.isSessionActive else { return }
            Task { await self.fetchLatest() }
        }
        // SSE liveness watchdog: reconnect after >40s of silence.
        Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            guard let self, self.pairing != nil, self.isSessionActive else { return }
            if Date().timeIntervalSince(self.lastSseActivity) > 40 {
                self.lastSseActivity = Date()
                self.sseTask?.cancel()
                self.connectSSE()
            }
        }

        // Fast user switching: only the macOS user on screen syncs.
        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification,
                             object: nil, queue: .main) { [weak self] _ in
            self?.pauseForInactiveSession()
        }
        wsCenter.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification,
                             object: nil, queue: .main) { [weak self] _ in
            self?.resumeForActiveSession()
        }

        // Watch internet reachability so the notch can prompt when offline.
        pathMonitor.pathUpdateHandler = { path in
            let offline = path.status != .satisfied
            DispatchQueue.main.async { NotchController.shared.setOffline(offline) }
        }
        pathMonitor.start(queue: DispatchQueue.global(qos: .utility))

        if isPaired {
            if isSessionActive {
                startSync()
            } else {
                // Launched while another macOS user is on screen: stay idle.
                LocalFileTransferManager.shared.suspend()
            }
        }
    }

    // MARK: - Fast user switching

    /// Whether this process's macOS user session is the one on the console.
    private static func currentSessionIsOnConsole() -> Bool {
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any] else { return true }
        return (info[kCGSessionOnConsoleKey as String] as? Bool) ?? true
    }

    /// Delivered on the main queue (see observer registration).
    private func pauseForInactiveSession() {
        guard isSessionActive else { return }
        isSessionActive = false
        sseTask?.cancel()
        sseTask = nil
        batteryReportTimer?.invalidate()
        batteryReportTimer = nil
        LocalFileTransferManager.shared.suspend()
    }

    /// Delivered on the main queue (see observer registration).
    private func resumeForActiveSession() {
        guard !isSessionActive else { return }
        isSessionActive = true
        // Nothing we did while away should be re-sent as "new".
        lastPasteboardChangeCount = NSPasteboard.general.changeCount
        LocalFileTransferManager.shared.resume()
        if isPaired { startSync() }
    }

    // MARK: - Pairing: show a code

    @MainActor
    func generateCode() async {
        pairError = nil
        do {
            let r = try await api.pairNew(deviceName: PairStore.deviceName)
            pendingPairing = Pairing(roomId: r.roomId, roomKey: r.roomKey,
                                     roomToken: r.roomToken, peerDeviceName: "")
            displayedCode = r.code
            displayedPairQRValue = r.qrValue ?? "rayclip://pair?code=\(r.code)&v=1"
            startStatusPolling(code: r.code, token: r.roomToken, expiresInSec: r.expiresInSec)
        } catch {
            pairError = "Couldn't reach the server. Check your connection."
        }
    }

    private func startStatusPolling(code: String, token: String, expiresInSec: Int) {
        statusTask?.cancel()
        statusTask = Task { [weak self] in
            let deadline = Date().addingTimeInterval(TimeInterval(expiresInSec))
            while !Task.isCancelled && Date() < deadline {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if Task.isCancelled { return }
                guard let self else { return }
                if let status = try? await self.api.pairStatus(code: code, token: token),
                   status.status == "claimed" {
                    await self.completeShowPairing(peerName: status.peerDeviceName ?? "A device")
                    return
                }
            }
            await self?.expirePairing()
        }
    }

    @MainActor
    private func completeShowPairing(peerName: String) {
        guard var p = pendingPairing else { return }
        p.peerDeviceName = peerName
        PairStore.save(p)
        pairing = p
        peerDeviceName = peerName
        isPaired = true
        displayedCode = nil
        displayedPairQRValue = nil
        pendingPairing = nil
        startSync()
        NotchController.shared.flashPairing("Paired with \(peerName)", symbol: "checkmark.circle.fill")
    }

    @MainActor
    private func expirePairing() {
        guard !isPaired else { return }
        displayedCode = nil
        displayedPairQRValue = nil
        pendingPairing = nil
        pairError = "Code expired. Generate a new one."
    }

    @MainActor
    func cancelPairing() {
        statusTask?.cancel()
        displayedCode = nil
        displayedPairQRValue = nil
        pendingPairing = nil
        pairError = nil
    }

    // MARK: - Pairing: enter a code

    @MainActor
    func submitCode(_ rawCode: String) async {
        pairError = nil
        let code = rawCode.trimmingCharacters(in: .whitespaces)
        guard code.count == 6, code.allSatisfy(\.isNumber) else {
            pairError = "Enter the 6-digit code."
            return
        }
        do {
            let r = try await api.pairClaim(code: code, deviceName: PairStore.deviceName)
            let shared = r.shared == true
            let p = Pairing(roomId: r.roomId, roomKey: r.roomKey,
                            roomToken: r.roomToken, peerDeviceName: r.peerDeviceName,
                            sharedWithOtherMacs: shared ? true : nil)
            PairStore.save(p)
            pairing = p
            peerDeviceName = r.peerDeviceName
            isPaired = true
            isSharedWithOtherMacs = shared
            startSync()
            NotchController.shared.flashPairing("Paired with \(r.peerDeviceName)", symbol: "checkmark.circle.fill")
        } catch RayClipAPI.APIError.http(let status) where status == 404 {
            pairError = "That code is invalid or expired."
        } catch {
            pairError = "Pairing failed. Try again."
        }
    }

    // MARK: - Add another Mac (invite into this room)

    /// Show a 6-digit code that another macOS user (or another Mac) enters to
    /// join this same pairing — no need to re-pair the phone.
    @MainActor
    func generateInvite() async {
        guard let p = pairing else { return }
        inviteError = nil
        creatingInvite = true
        defer { creatingInvite = false }
        do {
            let r = try await api.invite(roomId: p.roomId, token: p.roomToken, roomKey: p.roomKey,
                                         deviceName: PairStore.deviceName,
                                         peerDeviceName: p.peerDeviceName)
            inviteCode = r.code
            startInvitePolling(code: r.code, token: p.roomToken, expiresInSec: r.expiresInSec)
        } catch {
            inviteError = "Couldn't create a code. Check your connection."
        }
    }

    @MainActor
    func cancelInvite() {
        inviteTask?.cancel()
        inviteTask = nil
        inviteCode = nil
        inviteError = nil
    }

    private func startInvitePolling(code: String, token: String, expiresInSec: Int) {
        inviteTask?.cancel()
        inviteTask = Task { [weak self] in
            let deadline = Date().addingTimeInterval(TimeInterval(expiresInSec))
            while !Task.isCancelled && Date() < deadline {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if Task.isCancelled { return }
                guard let self else { return }
                if let status = try? await self.api.pairStatus(code: code, token: token),
                   status.status == "claimed" {
                    await self.completeInvite(joinedName: status.peerDeviceName ?? "Another Mac")
                    return
                }
            }
            await self?.expireInvite(code: code)
        }
    }

    @MainActor
    private func completeInvite(joinedName: String) {
        inviteTask = nil
        inviteCode = nil
        noteSharedWithOtherMac()
        NotchController.shared.flashPairing("Added \(joinedName)", symbol: "checkmark.circle.fill")
    }

    @MainActor
    private func expireInvite(code: String) {
        guard inviteCode == code else { return }
        inviteCode = nil
        inviteError = "Code expired. Create a new one."
    }

    /// Another Mac shares this room (learned from an invite or its traffic).
    private func noteSharedWithOtherMac() {
        guard pairing?.isShared != true else { return }
        if let updated = PairStore.markShared() { pairing = updated }
        DispatchQueue.main.async { self.isSharedWithOtherMacs = true }
    }

    // MARK: - Unpair

    /// Unpair everything: the phone and every Mac sharing this pairing.
    @MainActor
    func unpair() {
        // Tell the peer (so its notch/UI can show "Device unpaired" too), then
        // tear down locally.
        if let p = pairing {
            let api = self.api
            Task { try? await api.unpair(roomId: p.roomId, token: p.roomToken) }
        }
        clearPairingState()
        NotchController.shared.flashPairing("Device unpaired", symbol: "iphone.slash")
    }

    /// Remove only this Mac (this macOS user). The phone and the other Mac
    /// sharing the pairing keep syncing.
    @MainActor
    func leaveSharedPairing() {
        guard let p = pairing else { return }
        guard p.isShared else { unpair(); return }
        let api = self.api
        let deviceId = PairStore.deviceId
        let deviceName = PairStore.deviceName
        Task {
            try? await api.withdrawLocalPeer(roomId: p.roomId, token: p.roomToken, deviceId: deviceId)
            try? await api.leave(roomId: p.roomId, token: p.roomToken,
                                 deviceId: deviceId, deviceName: deviceName)
        }
        clearPairingState()
        NotchController.shared.flashPairing("This Mac was removed", symbol: "macbook")
    }

    /// The peer unpaired us (SSE `unpair` event). Tear down and tell the user.
    @MainActor
    private func handleRemoteUnpair() {
        guard isPaired else { return }
        clearPairingState()
        NotchController.shared.flashPairing("Device unpaired", symbol: "iphone.slash")
    }

    @MainActor
    private func clearPairingState() {
        statusTask?.cancel()
        inviteTask?.cancel()
        inviteTask = nil
        inviteCode = nil
        inviteError = nil
        isSharedWithOtherMacs = false
        sseTask?.cancel()
        batteryReportTimer?.invalidate()
        batteryReportTimer = nil
        lastReportedMacBattery = nil
        LocalFileTransferManager.shared.stop()
        PairStore.clear()
        pairing = nil
        isPaired = false
        peerDeviceName = ""
        displayedCode = nil
        displayedPairQRValue = nil
        pairError = nil
        lastClipText = ""
        lastClipDeviceName = ""
        lastClipDate = nil
        pendingImageDeviceName = nil
        pendingImageDate = nil
        fetchingImage = false
        localPendingImageData = nil
        localPendingImageContentType = "image/png"
        localPendingImageDeviceName = nil
        lastLocalHash = ""
        lastRemoteHash = ""
        lastRemoteId = ""
        lastRemoteHashDate = .distantPast
        syncPathLabel = nil
        syncPathLatencyMs = nil
        syncPathIsLocal = true
        // Keep the notch visible — it now shows a Pair button when unpaired.
        NotchController.shared.setPaired(false, peerName: nil)
    }

    // MARK: - Sync

    private func startSync() {
        let name = pairing?.peerDeviceName
        DispatchQueue.main.async {
            NotchController.shared.setPaired(true, peerName: name)
            NotchController.shared.clearPhoneBattery()
        }
        // Paired while another macOS user is on screen: wait for our session.
        guard isSessionActive else { return }
        LocalFileTransferManager.shared.start()
        connectSSE()
        startBatteryReporting()
        Task { await fetchLatest() }
        Task { await fetchStatus() }
    }

    private func startBatteryReporting() {
        batteryReportTimer?.invalidate()
        reportMacBattery(force: true)
        batteryReportTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
            self?.reportMacBattery(force: false)
        }
    }

    private func reportMacBattery(force: Bool) {
        guard let status = MacBatteryMonitor.currentStatus() else { return }
        guard let pairing else { return }
        if !force && status == lastReportedMacBattery { return }
        lastReportedMacBattery = status
        Task {
            try? await api.postStatus(
                roomId: pairing.roomId,
                token: pairing.roomToken,
                battery: status.percent,
                charging: status.charging,
                sourceDeviceId: PairStore.deviceId,
                sourceDeviceName: PairStore.deviceName
            )
        }
    }

    private func checkLocalClipboard() {
        guard let pairing, isSessionActive else { return }
        let pb = NSPasteboard.general
        let currentChangeCount = pb.changeCount
        guard currentChangeCount != lastPasteboardChangeCount else { return }
        lastPasteboardChangeCount = currentChangeCount
        guard let text = pb.string(forType: .string), !text.isEmpty else { return }
        let hash = Self.sha(text)
        if hash == lastLocalHash || hash == lastRemoteHash { return }
        lastLocalHash = hash
        Task { await uploadClip(text: text, pairing: pairing) }
    }

    private func uploadClip(text: String, pairing: Pairing) async {
        let localStart = Date()
        let deliveredLocally = await withCheckedContinuation { continuation in
            LocalFileTransferManager.shared.sendClipboard(text) { ok in
                continuation.resume(returning: ok)
            }
        }
        if deliveredLocally {
            await noteSyncPath(label: "Local Wi-Fi", local: true,
                               latencyMs: Int(Date().timeIntervalSince(localStart) * 1000))
            await recordLastClip(text: text, deviceName: PairStore.deviceName, source: .mac)
            return
        }

        guard let ciphertext = RayClipCrypto.encrypt(text, keyBase64url: pairing.roomKey) else { return }
        let serverStart = Date()
        do {
            try await api.postClip(roomId: pairing.roomId, token: pairing.roomToken,
                                   ciphertext: ciphertext,
                                   sourceDeviceId: PairStore.deviceId,
                                   sourceDeviceName: PairStore.deviceName)
            await noteSyncPath(label: "Server fallback", local: false,
                               latencyMs: Int(Date().timeIntervalSince(serverStart) * 1000))
            await recordLastClip(text: text, deviceName: PairStore.deviceName, source: .mac)
        } catch {
            // Keep lastLocalHash set; a later change will retry.
        }
    }

    private func connectSSE() {
        guard let pairing, isSessionActive else { return }
        sseTask?.cancel()
        sseTask = Task { [weak self] in
            guard let self, let url = self.api.eventsURL(roomId: pairing.roomId, deviceId: PairStore.deviceId) else { return }
            var req = URLRequest(url: url)
            req.addValue("Bearer \(pairing.roomToken)", forHTTPHeaderField: "Authorization")
            req.timeoutInterval = 86_400
            do {
                let (bytes, resp) = try await URLSession.shared.bytes(for: req)
                if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
                    throw URLError(.userAuthenticationRequired)
                }
                self.lastSseActivity = Date()
                for try await line in bytes.lines {
                    if Task.isCancelled { break }
                    self.lastSseActivity = Date()
                    if line.hasPrefix("data: ") {
                        await self.handleSSE(String(line.dropFirst(6)), pairing: pairing)
                    }
                }
            } catch {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if !Task.isCancelled { self.connectSSE() }
            }
        }
    }

    private func handleSSE(_ json: String, pairing: Pairing) async {
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

        // The peer unpaired — drop our pairing too.
        if obj["unpaired"] as? Bool == true {
            await handleRemoteUnpair()
            return
        }

        // Another device left the room (e.g. the other Mac user removed
        // itself). Informational only — we stay paired with the phone.
        if obj["left"] != nil { return }

        // Image notification: metadata only, no ciphertext. Don't auto-apply —
        // surface it for on-demand fetch.
        if let status = obj["status"] as? [String: Any] {
            if PairStore.isOtherMacDevice(status["sourceDeviceId"] as? String) {
                noteSharedWithOtherMac()
                return
            }
            await applyStatus(status)
            return
        }

        if let image = obj["image"] as? [String: Any] {
            let sourceDeviceId = image["sourceDeviceId"] as? String ?? ""
            if sourceDeviceId == PairStore.deviceId { return } // our own upload echoed back
            // Macs sharing a pairing only sync with the phone, never each other
            // (keeps e.g. work and personal clipboards apart).
            if PairStore.isOtherMacDevice(sourceDeviceId) { noteSharedWithOtherMac(); return }
            let deviceName = image["sourceDeviceName"] as? String ?? pairing.peerDeviceName
            var thumb: NSImage?
            if let tb = image["thumbnail"] as? String, !tb.isEmpty,
               let data = RayClipCrypto.decryptToData(tb, keyBase64url: pairing.roomKey) {
                thumb = NSImage(data: data)
            }
            await notePendingImage(deviceName: deviceName, thumbnail: thumb)
            return
        }

        guard let clip = obj["clip"] as? [String: Any],
              let id = clip["id"] as? String,
              let ciphertext = clip["ciphertext"] as? String,
              let sourceDeviceId = clip["sourceDeviceId"] as? String else { return }
        if PairStore.isOtherMacDevice(sourceDeviceId) { noteSharedWithOtherMac(); return }
        let deviceName = clip["sourceDeviceName"] as? String ?? pairing.peerDeviceName
        guard let text = RayClipCrypto.decrypt(ciphertext, keyBase64url: pairing.roomKey) else { return }
        if sourceDeviceId != PairStore.deviceId {
            await noteSyncPath(label: "Server fallback", local: false, latencyMs: nil)
        }
        await applyRemoteClip(text: text, id: id, sourceDeviceId: sourceDeviceId,
                              deviceName: deviceName, live: true)
    }

    @MainActor
    private func applyStatus(_ status: [String: Any]) {
        let sourceDeviceId = (status["sourceDeviceId"] as? String)?.nilIfEmpty
        let statusName = (status["sourceDeviceName"] as? String)?.nilIfEmpty
        let platform = (status["platform"] as? String)?.nilIfEmpty
        guard isPairedPhoneStatus(sourceDeviceId: sourceDeviceId,
                                  sourceDeviceName: statusName,
                                  platform: platform) else {
            return
        }

        if let name = statusName {
            PairStore.updatePeerDeviceName(name)
            peerDeviceName = name
            NotchController.shared.setPaired(true, peerName: name)
        }
        guard let battery = status["battery"] as? Int else { return }
        let charging = status["charging"] as? Bool ?? false
        guard isTrustedPhoneBattery(sourceDeviceId: sourceDeviceId,
                                    sourceDeviceName: statusName,
                                    platform: platform,
                                    battery: battery,
                                    charging: charging) else {
            NotchController.shared.clearPhoneBattery()
            return
        }
        NotchController.shared.setPhoneBattery(percent: battery, charging: charging)
    }

    private func fetchStatus() async {
        guard let pairing else { return }
        guard let s = try? await api.fetchStatus(roomId: pairing.roomId, token: pairing.roomToken) else { return }
        await MainActor.run {
            let statusName = s.sourceDeviceName?.nilIfEmpty
            guard self.isPairedPhoneStatus(sourceDeviceId: s.sourceDeviceId?.nilIfEmpty,
                                           sourceDeviceName: statusName,
                                           platform: s.platform?.nilIfEmpty) else {
                return
            }

            if let name = statusName {
                PairStore.updatePeerDeviceName(name)
                peerDeviceName = name
                NotchController.shared.setPaired(true, peerName: name)
            }
            if let battery = s.battery {
                let charging = s.charging ?? false
                guard self.isTrustedPhoneBattery(sourceDeviceId: s.sourceDeviceId?.nilIfEmpty,
                                                sourceDeviceName: statusName,
                                                platform: s.platform?.nilIfEmpty,
                                                battery: battery,
                                                charging: charging) else {
                    NotchController.shared.clearPhoneBattery()
                    return
                }
                NotchController.shared.setPhoneBattery(percent: battery, charging: charging)
            }
        }
    }

    @MainActor
    private func isPairedPhoneStatus(sourceDeviceId: String?,
                                     sourceDeviceName: String?,
                                     platform: String?) -> Bool {
        let sourceId = sourceDeviceId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if sourceId == PairStore.deviceId { return false }

        let normalizedPlatform = platform?.lowercased() ?? ""
        if normalizedPlatform == "mac" { return false }

        let normalizedId = sourceId.lowercased()
        if normalizedPlatform == "android" || normalizedId.hasPrefix("android-") {
            return !isMacDeviceName(sourceDeviceName)
        }
        if normalizedId.hasPrefix("mac-")
            || normalizedId.hasPrefix("macbook")
            || normalizedId == "mac"
            || normalizedId == "macbook-air" {
            return false
        }

        guard let name = sourceDeviceName?.nilIfEmpty, !isMacDeviceName(name) else { return false }

        if let expectedPhoneName = peerDeviceName.nilIfEmpty ?? pairing?.peerDeviceName.nilIfEmpty {
            return name.caseInsensitiveCompare(expectedPhoneName) == .orderedSame
        }
        return false
    }

    private func isTrustedPhoneBattery(sourceDeviceId: String?,
                                       sourceDeviceName: String?,
                                       platform: String?,
                                       battery: Int,
                                       charging: Bool) -> Bool {
        let sourceId = sourceDeviceId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard sourceId != PairStore.deviceId else { return false }

        let normalizedPlatform = platform?.lowercased() ?? ""
        if normalizedPlatform == "mac" { return false }
        if normalizedPlatform == "android" {
            return !isMacDeviceName(sourceDeviceName)
        }

        guard sourceId.lowercased().hasPrefix("android-"),
              !isMacDeviceName(sourceDeviceName) else {
            return false
        }

        return !matchesKnownMacBattery(percent: battery, charging: charging)
    }

    private func matchesKnownMacBattery(percent: Int, charging: Bool) -> Bool {
        if let last = lastReportedMacBattery,
           last.percent == percent,
           last.charging == charging {
            return true
        }
        if let current = MacBatteryMonitor.currentStatus(),
           current.percent == percent,
           current.charging == charging {
            return true
        }
        return false
    }

    private func isMacDeviceName(_ name: String?) -> Bool {
        guard let name = name?.nilIfEmpty else { return false }
        if name.caseInsensitiveCompare(PairStore.deviceName) == .orderedSame {
            return true
        }
        let normalizedName = name.lowercased()
        return normalizedName.contains("macbook")
            || normalizedName.contains("imac")
            || normalizedName.contains("mac mini")
            || normalizedName.contains("mac studio")
            || normalizedName.contains("mac pro")
    }

    @MainActor
    func updateLocalDeviceName(_ name: String) {
        PairStore.deviceName = name
        LocalFileTransferManager.shared.refreshLocalIdentity()
        guard let pairing else { return }
        Task {
            try? await api.postDeviceName(
                roomId: pairing.roomId,
                token: pairing.roomToken,
                sourceDeviceId: PairStore.deviceId,
                sourceDeviceName: PairStore.deviceName
            )
        }
    }

    @MainActor
    private func notePendingImage(deviceName: String, thumbnail: NSImage?) {
        localPendingImageData = nil
        localPendingImageContentType = "image/png"
        localPendingImageDeviceName = nil
        pendingImageDeviceName = deviceName
        pendingImageDate = Date()
        NotchController.shared.showScreenshot(thumbnail: thumbnail, deviceName: deviceName)
    }

    @MainActor
    func receiveLocalScreenshot(data: Data, contentType: String, deviceName: String) {
        localPendingImageData = data
        localPendingImageContentType = contentType.isEmpty ? "image/png" : contentType
        localPendingImageDeviceName = deviceName
        pendingImageDeviceName = deviceName
        pendingImageDate = Date()
        fetchingImage = false
        NotchController.shared.showScreenshot(thumbnail: NSImage(data: data), deviceName: deviceName)
    }

    @MainActor
    func receiveLocalClipboard(text: String, deviceName: String, sourceDeviceId: String, sentAtMs: Int64?) {
        let latencyMs: Int?
        if let sentAtMs {
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            let delta = max(0, nowMs - sentAtMs)
            latencyMs = Int(min(delta, 60_000))
        } else {
            latencyMs = nil
        }
        noteSyncPath(label: "Local Wi-Fi", local: true, latencyMs: latencyMs)
        applyRemoteClip(text: text, id: "local-\(Self.sha(text))", sourceDeviceId: sourceDeviceId,
                        deviceName: deviceName, live: true)
    }

    @MainActor
    private func noteSyncPath(label: String, local: Bool, latencyMs: Int?) {
        syncPathLabel = label
        syncPathIsLocal = local
        syncPathLatencyMs = latencyMs
    }

    private enum ImageAction { case copy, download, edit, open }

    /// Copy the pending screenshot to the clipboard (menu bar + notification).
    @MainActor func fetchPendingImage() { performImageAction(.copy) }

    /// Fetch the full screenshot and open it in the default image viewer.
    /// Unlike Copy/Edit/Download this does NOT consume the notch's screenshot —
    /// the user can still act on it afterwards. (Opening needs the bytes, so the
    /// image is downloaded to ~/Downloads first; that's the file we open.)
    @MainActor func openPendingImage() { performImageAction(.open) }

    /// Save the pending screenshot to ~/Downloads.
    @MainActor func downloadPendingImage() { performImageAction(.download) }

    /// Save the screenshot and open it for editing. For now this hands off to
    /// the system image editor (Preview's markup: arrows, shapes, crop, …);
    /// a built-in annotation editor will replace this later.
    @MainActor func editPendingImage() { performImageAction(.edit) }

    @MainActor
    private func performImageAction(_ action: ImageAction) {
        guard !fetchingImage else { return }

        if let bytes = localPendingImageData {
            fetchingImage = true
            let contentType = localPendingImageContentType
            let deviceName = localPendingImageDeviceName ?? pendingImageDeviceName ?? peerDeviceName
            switch action {
            case .copy:
                if let image = NSImage(data: bytes) {
                    applyImageCopy(image, deviceName: deviceName)
                } else {
                    failPendingImage()
                }
            case .download:
                saveImageToDownloads(bytes, contentType: contentType, deviceName: deviceName)
            case .edit:
                openImageForEditing(bytes, contentType: contentType, deviceName: deviceName)
            case .open:
                openImageForViewing(bytes, contentType: contentType)
            }
            return
        }

        guard let pairing else { return }
        fetchingImage = true
        Task {
            let dto = try? await api.fetchImage(roomId: pairing.roomId, token: pairing.roomToken)
            guard let dto, let ciphertext = dto.ciphertext,
                  let bytes = RayClipCrypto.decryptToData(ciphertext, keyBase64url: pairing.roomKey) else {
                self.failPendingImage()
                return
            }
            let deviceName = dto.sourceDeviceName ?? pairing.peerDeviceName
            switch action {
            case .copy:
                if let image = NSImage(data: bytes) {
                    self.applyImageCopy(image, deviceName: deviceName)
                } else {
                    self.failPendingImage()
                }
            case .download:
                self.saveImageToDownloads(bytes, contentType: dto.contentType, deviceName: deviceName)
            case .edit:
                self.openImageForEditing(bytes, contentType: dto.contentType, deviceName: deviceName)
            case .open:
                self.openImageForViewing(bytes, contentType: dto.contentType)
            }
        }
    }

    @MainActor
    private func applyImageCopy(_ image: NSImage, deviceName: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([image])
        clearPendingImage()
        lastClipText = "🖼 Screenshot copied"
        lastClipDeviceName = deviceName
        lastClipDate = Date()
    }

    @MainActor
    private func saveImageToDownloads(_ data: Data, contentType: String, deviceName: String) {
        _ = writeScreenshot(data, contentType: contentType)
        clearPendingImage()
        lastClipText = "🖼 Screenshot saved to Downloads"
        lastClipDeviceName = deviceName
        lastClipDate = Date()
    }

    @MainActor
    private func openImageForEditing(_ data: Data, contentType: String, deviceName: String) {
        if let url = writeScreenshot(data, contentType: contentType) {
            // Interim: open in the system editor. TODO: replace with the built-in
            // Rayclip annotation editor (arrows, blur, censor, crop, lines).
            NSWorkspace.shared.open(url)
        }
        clearPendingImage()
        lastClipText = "🖼 Screenshot opened for editing"
        lastClipDeviceName = deviceName
        lastClipDate = Date()
    }

    /// Download the screenshot and open it in the default viewer (Preview).
    /// Leaves the pending image intact so the notch keeps showing it.
    @MainActor
    private func openImageForViewing(_ data: Data, contentType: String) {
        if let url = writeScreenshot(data, contentType: contentType) {
            NSWorkspace.shared.open(url)
        }
        fetchingImage = false // release the in-flight guard; don't clear the screenshot
    }

    /// Write the screenshot to ~/Downloads with a timestamped name; returns the URL.
    @MainActor
    private func writeScreenshot(_ data: Data, contentType: String) -> URL? {
        let ext = (contentType.contains("jpeg") || contentType.contains("jpg")) ? "jpg"
            : contentType.contains("webp") ? "webp" : "png"
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let name = "Rayclip Screenshot \(fmt.string(from: Date())).\(ext)"
        guard let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else { return nil }
        let url = dir.appendingPathComponent(name)
        do { try data.write(to: url); return url } catch { return nil }
    }

    @MainActor
    private func clearPendingImage() {
        pendingImageDeviceName = nil
        pendingImageDate = nil
        fetchingImage = false
        localPendingImageData = nil
        localPendingImageContentType = "image/png"
        localPendingImageDeviceName = nil
    }

    @MainActor
    private func failPendingImage() {
        // Image gone (expired) or undecryptable — clear the prompt.
        clearPendingImage()
    }

    private func fetchLatest() async {
        guard let pairing else { return }
        guard let dto = try? await api.fetchLatest(roomId: pairing.roomId, token: pairing.roomToken) else { return }
        if PairStore.isOtherMacDevice(dto.sourceDeviceId) { noteSharedWithOtherMac(); return }
        guard let text = RayClipCrypto.decrypt(dto.ciphertext, keyBase64url: pairing.roomKey) else { return }
        await applyRemoteClip(text: text, id: dto.id, sourceDeviceId: dto.sourceDeviceId,
                              deviceName: dto.sourceDeviceName ?? pairing.peerDeviceName)
    }

    @MainActor
    private func applyRemoteClip(text: String, id: String, sourceDeviceId: String,
                                 deviceName: String, live: Bool = false) {
        let hash = Self.sha(text)
        if sourceDeviceId == PairStore.deviceId || id == lastRemoteId { return }
        if hash == lastRemoteHash, Date().timeIntervalSince(lastRemoteHashDate) < 8 {
            return
        }
        lastRemoteId = id
        lastRemoteHash = hash
        lastRemoteHashDate = Date()
        lastLocalHash = hash
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        lastPasteboardChangeCount = pb.changeCount
        recordLastClip(text: text, deviceName: deviceName, source: .android)
        // Notify the notch only for clips that arrive live (not catch-up fetches
        // on connect), so it doesn't pop on every launch.
        if live {
            NotchController.shared.noteClip(text: text, deviceName: deviceName)
        }
    }

    @MainActor
    func copyHistoryItem(_ item: ClipboardHistoryItem) {
        let hash = Self.sha(item.text)
        let activePairing = pairing

        // We update the pasteboard manually here, so suppress the poller's
        // duplicate send and explicitly sync the selected history item below.
        lastLocalHash = hash

        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(item.text, forType: .string)
        lastPasteboardChangeCount = pb.changeCount

        lastClipText = item.text
        lastClipDeviceName = item.deviceName
        lastClipDate = Date()

        if let activePairing {
            Task { await self.uploadClip(text: item.text, pairing: activePairing) }
        }
    }

    @MainActor
    func deleteHistoryItem(_ item: ClipboardHistoryItem) {
        clipboardHistory.removeAll { $0.id == item.id }
        saveClipboardHistory()
        if lastClipText == item.text && lastClipDeviceName == item.deviceName {
            if let latest = clipboardHistory.first {
                lastClipText = latest.text
                lastClipDeviceName = latest.deviceName
                lastClipDate = latest.createdAt
            } else {
                lastClipText = ""
                lastClipDeviceName = ""
                lastClipDate = nil
            }
        }
    }

    @MainActor
    func clearClipboardHistory() {
        guard !clipboardHistory.isEmpty || !lastClipText.isEmpty else { return }
        clipboardHistory.removeAll()
        saveClipboardHistory()
        lastClipText = ""
        lastClipDeviceName = ""
        lastClipDate = nil
    }

    @MainActor
    private func recordLastClip(text: String, deviceName: String, source: ClipboardHistoryItem.Source) {
        lastClipText = text
        lastClipDeviceName = deviceName
        let date = Date()
        lastClipDate = date
        addClipboardHistory(text: text, deviceName: deviceName, source: source, createdAt: date)
    }

    @MainActor
    private func addClipboardHistory(text: String, deviceName: String, source: ClipboardHistoryItem.Source, createdAt: Date) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        clipboardHistory.removeAll { $0.text == text }
        clipboardHistory.insert(
            ClipboardHistoryItem(
                id: UUID(),
                text: text,
                deviceName: deviceName,
                source: source,
                createdAt: createdAt
            ),
            at: 0
        )
        if clipboardHistory.count > Self.clipboardHistoryLimit {
            clipboardHistory.removeLast(clipboardHistory.count - Self.clipboardHistoryLimit)
        }
        saveClipboardHistory()
    }

    private func saveClipboardHistory() {
        guard let data = try? JSONEncoder().encode(clipboardHistory) else { return }
        UserDefaults.standard.set(data, forKey: Self.clipboardHistoryKey)
    }

    private static func loadClipboardHistory() -> [ClipboardHistoryItem] {
        guard let data = UserDefaults.standard.data(forKey: clipboardHistoryKey),
              let items = try? JSONDecoder().decode([ClipboardHistoryItem].self, from: data) else {
            return []
        }
        return Array(items.prefix(clipboardHistoryLimit))
    }

    private static func sha(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
