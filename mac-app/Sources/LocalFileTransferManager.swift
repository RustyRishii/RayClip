import Foundation
import AppKit
import CryptoKit
import Darwin
import Network
import UniformTypeIdentifiers

struct LocalTransferFile: Identifiable, Equatable {
    let id: String
    let url: URL
    var name: String
    let relativePath: String?
    let size: Int64
    let sizeText: String
    let badge: String
}

enum LocalTransferDirection {
    case idle
    case sending
    case receiving
}

/// Direct LAN file transfer. Bonjour discovers the paired Android device and a
/// small framed TCP protocol carries encrypted file metadata + chunks.
final class LocalFileTransferManager: ObservableObject {
    static let shared = LocalFileTransferManager()

    static let maxFiles = 25
    private static let serviceType = "_rayclip._tcp"
    private static let fixedPort: UInt16 = 47857
    private static let chunkSize = 4 * 1024 * 1024
    private static let maxFrameSize = 8 * 1024 * 1024
    private static let maxScreenshotBytes: Int64 = 8 * 1024 * 1024
    private static let maxClipboardBytes: Int64 = 256 * 1024
    private static let maxFileSendRetries = 5
    private static let payloadSendRetries = 1
    private static let payloadFirstTimeout: TimeInterval = 0.35
    private static let payloadRetryTimeout: TimeInterval = 0.55
    private static let payloadRetryDelay: TimeInterval = 0.08
    private static let partialsFolder = ".rayclip-partials"
    private static let stagedPathsDefaultsKey = "rayclip.local-files.staged-paths.v1"
    private static let autoSendOnDropDefaultsKey = "rayclip.local-files.auto-send-on-drop"
    private static let fixedPortProbeTimeout: TimeInterval = 1.0
    private static let serverPeerProbeTimeout: TimeInterval = 1.25
    private static let localPeerAnnounceInterval: TimeInterval = 12
    private static let localPeerRefreshDelay: TimeInterval = 0.35
    private static let initialFileSendDelay: TimeInterval = 0.0
    private static let retryFileSendDelayStep: TimeInterval = 0.35
    private static let fileConnectTimeout: TimeInterval = 2.75
    private static let completionFeedbackDelay: TimeInterval = 0.08
    private static let cachedPeerDefaultsPrefix = "rayclip.local-peer-endpoint.v2."
    private static let fileReceivedRevealSeconds: TimeInterval = 6.4 * 0.65
    private static let sameWifiRejectRevealSeconds: TimeInterval = 4
    private static let reachabilityResumeInterval: TimeInterval = 3
    private static let transferReachabilityMessage = "Keep both devices on Wi-Fi"

    @Published private(set) var dropTargeted = false
    @Published private(set) var pendingFiles: [LocalTransferFile] = []
    @Published private(set) var busy = false
    @Published private(set) var transferDirection: LocalTransferDirection = .idle
    @Published private(set) var progress: Double?
    @Published private(set) var statusText = "Drop files here"
    @Published private(set) var lastReceivedFiles: [LocalTransferFile] = []
    @Published private(set) var lastReceivedDeviceName = ""
    @Published private(set) var queuedFiles: [LocalTransferFile] = []
    @Published private(set) var sendCompletionToken = 0
    @Published private(set) var autoSendOnDropEnabled = LocalFileTransferManager.loadAutoSendOnDropEnabled()

    private let queue = DispatchQueue(label: "rayclip.local-files", qos: .utility)
    private let api = RayClipAPI(baseURL: RayClipConfig.serverURL)
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var peerEndpoint: NWEndpoint?
    private var localListenPort: UInt16 = 47857
    private var announceTimer: DispatchSourceTimer?
    private var activeRoomId = ""
    private let outboundLock = NSLock()
    private let incomingLock = NSLock()
    private var outboundTransferID = UUID()
    private var activeOutboundConnection: NWConnection?
    private var activeIncomingConnection: NWConnection?
    private var activeIncomingPartialURL: URL?
    private var incomingCancelRequested = false
    private var activeOutgoingFileIDs = Set<String>()
    private var reachabilityResumeTimer: DispatchSourceTimer?
    private var resumePendingWhenReachable = false
    /// True while this macOS user session is not the one on screen (fast user
    /// switching). Another user's Rayclip may own port 47857 + the Bonjour
    /// service then, so we stay fully offline until our session is active.
    private var suspended = false

    private init() {
        restoreStagedState()
    }

    func start() {
        guard !suspended else { return }
        guard let pairing = PairStore.load() else { stop(); return }
        if activeRoomId == pairing.roomId, listener != nil, browser != nil { return }
        stop()
        activeRoomId = pairing.roomId
        peerEndpoint = loadSavedPeerEndpoint(roomId: pairing.roomId)
        startListener(pairing: pairing)
        startBrowser(pairing: pairing)
        startPeerAnnouncements(pairing: pairing)
    }

    /// Our user session was switched away: release the LAN port, stop
    /// advertising, and withdraw the server-side LAN hint so the phone talks to
    /// whichever Mac user is now on screen.
    func suspend() {
        suspended = true
        stop()
        guard let pairing = PairStore.load() else { return }
        Task {
            try? await api.withdrawLocalPeer(roomId: pairing.roomId,
                                             token: pairing.roomToken,
                                             deviceId: PairStore.deviceId)
        }
    }

    /// Our user session is on screen again.
    func resume() {
        suspended = false
        start()
    }

    func stop() {
        stopReachabilityResume()
        cancelOutgoingTransfer()
        cancelIncomingTransfer(removePartial: false)
        listener?.cancel()
        listener = nil
        browser?.cancel()
        browser = nil
        announceTimer?.cancel()
        announceTimer = nil
        peerEndpoint = nil
        localListenPort = Self.fixedPort
        activeRoomId = ""
        DispatchQueue.main.async {
            self.busy = false
            self.transferDirection = .idle
            self.progress = nil
            self.dropTargeted = false
        }
    }

    func setDropTargeted(_ targeted: Bool) {
        DispatchQueue.main.async {
            guard self.dropTargeted != targeted else { return }
            self.dropTargeted = targeted
            if targeted {
                NotchController.shared.revealFiles(seconds: 3)
            }
        }
    }

    func setAutoSendOnDropEnabled(_ enabled: Bool) {
        autoSendOnDropEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.autoSendOnDropDefaultsKey)
        if enabled, !busy, !pendingFiles.isEmpty {
            sendPending()
        }
    }

    func stage(providers: [NSItemProvider]) -> Bool {
        guard !providers.isEmpty else { return false }
        guard let pairing = PairStore.load() else {
            rejectUnpairedDrop()
            return true
        }
        start()
        verifyLocalPeerReachableForDrop(pairing: pairing) { [weak self] reachable in
            guard let self else { return }
            guard reachable else {
                self.rejectSameWifiDrop()
                return
            }
            DispatchQueue.main.async {
                self.loadDropURLs(from: providers)
            }
        }
        return true
    }

    private func loadDropURLs(from providers: [NSItemProvider]) {
        let group = DispatchGroup()
        let lock = NSLock()
        var urls: [URL] = []

        for provider in providers.prefix(Self.maxFiles) {
            guard provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else { continue }
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                var url: URL?
                if let u = item as? URL {
                    url = u
                } else if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let str = item as? String {
                    url = URL(string: str)
                }
                if let url {
                    lock.lock()
                    urls.append(url)
                    lock.unlock()
                }
            }
        }

        group.notify(queue: .main) {
            self.acceptStage(urls: urls)
        }
    }

    func stage(urls: [URL]) {
        guard let pairing = PairStore.load() else {
            rejectUnpairedDrop()
            return
        }
        start()
        verifyLocalPeerReachableForDrop(pairing: pairing) { [weak self] reachable in
            guard let self else { return }
            guard reachable else {
                self.rejectSameWifiDrop()
                return
            }
            DispatchQueue.main.async {
                self.acceptStage(urls: urls)
            }
        }
    }

    private func acceptStage(urls: [URL]) {
        guard PairStore.load() != nil else {
            rejectUnpairedDrop()
            return
        }
        let incoming = preparedFiles(from: urls)
        guard !incoming.isEmpty else {
            statusText = pendingFiles.isEmpty ? "Drop up to \(Self.maxFiles) files" : selectionStatus(for: pendingFiles.count)
            NotchController.shared.revealFiles(seconds: 4)
            return
        }

        if busy {
            queueIncomingFilesForNextSend(incoming)
            NotchController.shared.revealFiles(seconds: 5)
            return
        }

        var merged = pendingFiles
        var seen = Set(merged.map(\.id))
        var added = 0
        var duplicateCount = 0
        var overflowCount = 0

        for file in incoming {
            guard seen.insert(file.id).inserted else {
                duplicateCount += 1
                continue
            }
            guard merged.count < Self.maxFiles else {
                overflowCount += 1
                continue
            }
            merged.append(file)
            added += 1
        }

        guard added > 0 else {
            if merged.count >= Self.maxFiles {
                statusText = "\(Self.maxFiles) files selected for sending"
            } else if duplicateCount > 0 {
                statusText = "Already selected"
            } else if overflowCount > 0 {
                statusText = "You can send up to \(Self.maxFiles) files"
            } else {
                statusText = selectionStatus(for: merged.count)
            }
            NotchController.shared.revealFiles(seconds: 4)
            return
        }

        pendingFiles = merged
        lastReceivedFiles = []
        lastReceivedDeviceName = ""
        if overflowCount > 0 || merged.count >= Self.maxFiles {
            statusText = "\(Self.maxFiles) files selected for sending"
        } else {
            statusText = selectionStatus(for: merged.count)
        }
        progress = nil
        persistStagedState()
        if autoSendOnDropEnabled {
            sendPending()
            return
        }
        NotchController.shared.revealFiles(seconds: 6)
    }

    func clearPending() {
        let canceled = busy
        stopReachabilityResume()
        if canceled {
            cancelActiveTransfer()
            busy = false
            transferDirection = .idle
            statusText = "Transfer canceled"
        }
        pendingFiles = []
        queuedFiles = []
        activeOutgoingFileIDs = []
        progress = nil
        persistStagedState()
        if !canceled {
            statusText = "Drop up to \(Self.maxFiles) files"
        }
        NotchController.shared.revealFiles(seconds: 3)
    }

    func removePendingFile(id: String) {
        if busy {
            guard transferDirection == .sending &&
                    (pendingFiles.contains(where: { $0.id == id }) ||
                     activeOutgoingFileIDs.contains(id)) else {
                statusText = "Wait for this transfer to finish"
                return
            }
            stopReachabilityResume()
            cancelOutgoingTransfer()
            busy = false
            transferDirection = .idle
            progress = nil
            pendingFiles.removeAll { $0.id == id }
            mergeQueuedIntoPending()
            statusText = pendingFiles.isEmpty ? "Transfer canceled" : selectionStatus(for: pendingFiles.count)
            persistStagedState()
            NotchController.shared.revealFiles(seconds: pendingFiles.isEmpty ? 3 : 5)
            return
        }
        pendingFiles.removeAll { $0.id == id }
        if pendingFiles.isEmpty {
            stopReachabilityResume()
        }
        statusText = selectionStatus(for: pendingFiles.count)
        progress = nil
        persistStagedState()
        NotchController.shared.revealFiles(seconds: pendingFiles.isEmpty ? 3 : 5)
    }

    func renamePendingFile(id: String, baseName: String) {
        guard !busy else {
            statusText = "Wait for this transfer to finish"
            return
        }
        guard let idx = pendingFiles.firstIndex(where: { $0.id == id }) else { return }

        let trimmed = baseName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\n", with: " ")
        guard !trimmed.isEmpty else {
            statusText = "Name can't be empty"
            return
        }

        let ext = (pendingFiles[idx].name as NSString).pathExtension
        let proposed = ext.isEmpty ? trimmed : "\(trimmed).\(ext)"
        var candidate = proposed
        var suffix = 2
        while pendingFiles.contains(where: { $0.id != id && $0.name.caseInsensitiveCompare(candidate) == .orderedSame }) {
            candidate = ext.isEmpty ? "\(trimmed) \(suffix)" : "\(trimmed) \(suffix).\(ext)"
            suffix += 1
        }
        pendingFiles[idx].name = candidate
        persistStagedState()
        statusText = selectionStatus(for: pendingFiles.count)
        NotchController.shared.revealFiles(seconds: 4)
    }

    func sendPending() {
        guard !busy else {
            statusText = "Wait for this transfer to finish"
            return
        }
        guard !pendingFiles.isEmpty else {
            statusText = "Drop up to \(Self.maxFiles) files"
            NotchController.shared.revealFiles(seconds: 3)
            return
        }
        send(files: pendingFiles, clearWhenDone: true)
    }

    func send(urls: [URL]) {
        let files = preparedFiles(from: urls)
        guard !files.isEmpty else {
            DispatchQueue.main.async { self.statusText = "File is not available" }
            return
        }
        if busy {
            DispatchQueue.main.async {
                self.queueIncomingFilesForNextSend(files)
                NotchController.shared.revealFiles(seconds: 5)
            }
            return
        }
        send(files: files, clearWhenDone: false)
    }

    func refreshLocalIdentity() {
        guard let pairing = PairStore.load() else { return }
        announceLocalPeer(pairing: pairing, immediate: true)
    }

    func sendClipboard(_ text: String, completion: @escaping (Bool) -> Void) {
        guard let pairing = PairStore.load(),
              let bytes = text.data(using: .utf8),
              !bytes.isEmpty,
              Int64(bytes.count) <= Self.maxClipboardBytes else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        start()
        let payload = LocalPayload(
            name: "Clipboard.txt",
            mimeType: "text/plain; charset=utf-8",
            kind: "clipboard",
            bytes: bytes,
            sentAtMs: Int64(Date().timeIntervalSince1970 * 1000)
        )
        sendPayloadWithRetry(payload, pairing: pairing, attempt: 0, completion: completion)
    }

    private func sendPayloadWithRetry(_ payload: LocalPayload, pairing: Pairing, attempt: Int,
                                      completion: @escaping (Bool) -> Void) {
        let timeout = attempt == 0 ? Self.payloadFirstTimeout : Self.payloadRetryTimeout

        let retry: () -> Void = {
            guard attempt < Self.payloadSendRetries else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            let delay = Self.payloadRetryDelay * Double(attempt + 1)
            self.queue.asyncAfter(deadline: .now() + delay) {
                self.sendPayloadWithRetry(payload, pairing: pairing, attempt: attempt + 1, completion: completion)
            }
        }

        let attemptSend: (NWEndpoint) -> Void = { endpoint in
            self.openAndSendPayload(payload, endpoint: endpoint, pairing: pairing,
                                    requireAck: true, timeout: timeout) { ok in
                if ok {
                    completion(true)
                    return
                }
                self.peerEndpoint = nil
                self.clearCachedPeerEndpoint(roomId: pairing.roomId)
                retry()
            }
        }

        queue.async {
            if attempt == 0, let endpoint = self.peerEndpoint {
                attemptSend(endpoint)
                return
            }
            self.findPeerEndpoint(pairing: pairing) { endpoint in
                guard let endpoint else {
                    retry()
                    return
                }
                self.peerEndpoint = endpoint
                attemptSend(endpoint)
            }
        }
    }

    private func preparedFiles(from urls: [URL]) -> [LocalTransferFile] {
        var seen = Set<String>()
        var out: [LocalTransferFile] = []

        func appendFile(_ fileURL: URL, relativePath: String?) {
            guard out.count < Self.maxFiles else { return }
            let key = fileURL.standardizedFileURL.path
            guard seen.insert(key).inserted else { return }
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else { return }
            let size = Int64(values.fileSize ?? 0)
            out.append(LocalTransferFile(
                id: key,
                url: fileURL,
                name: fileURL.lastPathComponent,
                relativePath: relativePath,
                size: size,
                sizeText: Self.sizeText(size),
                badge: Self.badge(forExtension: fileURL.pathExtension)
            ))
        }

        for url in urls {
            guard out.count < Self.maxFiles else { break }
            let key = url.standardizedFileURL.path
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey]) else { continue }
            if values.isRegularFile == true {
                appendFile(url, relativePath: nil)
                continue
            }
            guard values.isDirectory == true else { continue }
            let rootName = Self.sanitizedPathComponent(url.lastPathComponent.nilIfEmpty ?? "Folder")
            let rootPath = key
            let enumerator = FileManager.default.enumerator(
                at: url,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            )
            while out.count < Self.maxFiles, let item = enumerator?.nextObject() as? URL {
                guard let itemValues = try? item.resourceValues(forKeys: [.isRegularFileKey]),
                      itemValues.isRegularFile == true else { continue }
                let itemPath = item.standardizedFileURL.path
                let suffix: String
                if itemPath.hasPrefix(rootPath + "/") {
                    suffix = String(itemPath.dropFirst(rootPath.count + 1))
                } else {
                    suffix = item.lastPathComponent
                }
                let relative = ([rootName] + suffix.split(separator: "/").map(String.init))
                    .map(Self.sanitizedPathComponent)
                    .filter { !$0.isEmpty }
                    .joined(separator: "/")
                appendFile(item, relativePath: relative.nilIfEmpty)
            }
        }
        return out
    }

    private func selectionStatus(for count: Int) -> String {
        switch count {
        case 0: return "Drop up to \(Self.maxFiles) files"
        case 1: return "1 file selected for sending"
        default: return "\(count) files selected for sending"
        }
    }

    private static func loadAutoSendOnDropEnabled() -> Bool {
        UserDefaults.standard.bool(forKey: autoSendOnDropDefaultsKey)
    }

    private func rejectUnpairedDrop() {
        DispatchQueue.main.async {
            self.dropTargeted = false
            self.pendingFiles = []
            self.queuedFiles = []
            self.progress = nil
            self.statusText = "Please pair your phone to send files"
            NotchController.shared.revealFiles(seconds: 5)
        }
    }

    private func rejectSameWifiDrop() {
        DispatchQueue.main.async {
            self.dropTargeted = false
            if !self.busy {
                self.progress = nil
            }
            self.statusText = Self.transferReachabilityMessage
            NotchController.shared.revealFiles(seconds: Self.sameWifiRejectRevealSeconds)
        }
    }

    private func queueIncomingFilesForNextSend(_ incoming: [LocalTransferFile]) {
        var queued = queuedFiles
        var seen = Set(queued.map(\.id))
        seen.formUnion(pendingFiles.map(\.id))
        seen.formUnion(activeOutgoingFileIDs)

        var added = 0
        var overflow = 0
        var duplicates = 0

        for file in incoming {
            guard seen.insert(file.id).inserted else {
                duplicates += 1
                continue
            }
            guard queued.count < Self.maxFiles else {
                overflow += 1
                continue
            }
            queued.append(file)
            added += 1
        }

        queuedFiles = queued
        persistStagedState()
        if added > 0 {
            statusText = added == 1 ? "1 file saved for next send" : "\(added) files saved for next send"
            return
        } else if overflow > 0 {
            statusText = "Queue full (max \(Self.maxFiles) files)"
        } else if duplicates > 0 {
            statusText = "Already queued"
        } else {
            statusText = "Wait for this transfer to finish"
        }
    }

    private func mergeQueuedIntoPending() {
        guard !queuedFiles.isEmpty else { return }
        var merged = pendingFiles
        var seen = Set(merged.map(\.id))
        var carry: [LocalTransferFile] = []

        for file in queuedFiles {
            if seen.contains(file.id) { continue }
            if merged.count < Self.maxFiles {
                merged.append(file)
                seen.insert(file.id)
            } else {
                carry.append(file)
            }
        }

        pendingFiles = merged
        queuedFiles = carry
        persistStagedState()
    }

    private func beginOutgoingTransfer() -> UUID {
        outboundLock.lock()
        defer { outboundLock.unlock() }
        let id = UUID()
        outboundTransferID = id
        return id
    }

    private func isOutgoingTransferCurrent(_ transferID: UUID) -> Bool {
        outboundLock.lock()
        defer { outboundLock.unlock() }
        return outboundTransferID == transferID
    }

    private func setActiveOutboundConnection(_ connection: NWConnection?) {
        outboundLock.lock()
        activeOutboundConnection = connection
        outboundLock.unlock()
    }

    private func clearActiveOutboundConnection(_ connection: NWConnection? = nil) {
        outboundLock.lock()
        if connection == nil || activeOutboundConnection === connection {
            activeOutboundConnection = nil
        }
        outboundLock.unlock()
    }

    private func cancelOutgoingTransfer() {
        let replacementID = UUID()
        outboundLock.lock()
        outboundTransferID = replacementID
        let connection = activeOutboundConnection
        activeOutboundConnection = nil
        outboundLock.unlock()
        activeOutgoingFileIDs = []
        connection?.cancel()
    }

    func cancelActiveTransfer() {
        stopReachabilityResume()
        switch transferDirection {
        case .receiving:
            cancelIncomingTransfer(removePartial: true)
        case .sending:
            cancelOutgoingTransfer()
        case .idle:
            cancelOutgoingTransfer()
            cancelIncomingTransfer(removePartial: false)
        }
        DispatchQueue.main.async {
            self.busy = false
            self.transferDirection = .idle
            self.progress = nil
            self.activeOutgoingFileIDs = []
            self.statusText = "Transfer canceled"
            NotchController.shared.revealFiles(seconds: 3)
        }
    }

    private func setActiveIncomingConnection(_ connection: NWConnection?) {
        incomingLock.lock()
        activeIncomingConnection = connection
        incomingCancelRequested = false
        incomingLock.unlock()
    }

    private func setActiveIncomingPartialURL(_ url: URL?) {
        incomingLock.lock()
        activeIncomingPartialURL = url
        incomingLock.unlock()
    }

    private func clearActiveIncomingConnection(_ connection: NWConnection? = nil) {
        incomingLock.lock()
        if connection == nil || activeIncomingConnection === connection {
            activeIncomingConnection = nil
            activeIncomingPartialURL = nil
            incomingCancelRequested = false
        }
        incomingLock.unlock()
    }

    private func isIncomingCancelRequested() -> Bool {
        incomingLock.lock()
        defer { incomingLock.unlock() }
        return incomingCancelRequested
    }

    private func cancelIncomingTransfer(removePartial: Bool) {
        incomingLock.lock()
        incomingCancelRequested = true
        let connection = activeIncomingConnection
        let partialURL = activeIncomingPartialURL
        activeIncomingConnection = nil
        activeIncomingPartialURL = nil
        incomingLock.unlock()
        connection?.cancel()
        if removePartial, let partialURL {
            try? FileManager.default.removeItem(at: partialURL)
        }
    }

    private func finishIncomingFailure(_ message: String, connection: NWConnection) {
        let canceled = isIncomingCancelRequested()
        connection.cancel()
        clearActiveIncomingConnection(connection)
        DispatchQueue.main.async {
            self.busy = false
            self.transferDirection = .idle
            self.progress = nil
            self.statusText = canceled ? "Transfer canceled" : message
            NotchController.shared.revealFiles(seconds: canceled ? 3 : 4)
        }
    }

    private func startReachabilityResume() {
        guard reachabilityResumeTimer == nil else { return }
        resumePendingWhenReachable = true
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Self.reachabilityResumeInterval,
                       repeating: Self.reachabilityResumeInterval)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            guard self.resumePendingWhenReachable else {
                self.stopReachabilityResume()
                return
            }
            guard let pairing = PairStore.load() else {
                self.stopReachabilityResume()
                return
            }
            DispatchQueue.main.async {
                guard !self.busy, !self.pendingFiles.isEmpty else {
                    if self.pendingFiles.isEmpty {
                        self.stopReachabilityResume()
                    }
                    return
                }
            }
            self.findPeerEndpoint(pairing: pairing) { [weak self] endpoint in
                guard let self else { return }
                guard let endpoint else { return }
                self.resumePendingFilesWhenReachable(endpoint: endpoint)
            }
        }
        reachabilityResumeTimer = timer
        timer.resume()
    }

    private func stopReachabilityResume() {
        resumePendingWhenReachable = false
        reachabilityResumeTimer?.cancel()
        reachabilityResumeTimer = nil
    }

    private func resumePendingFilesWhenReachable(endpoint: NWEndpoint? = nil) {
        guard resumePendingWhenReachable else { return }
        if let endpoint {
            peerEndpoint = endpoint
        }
        stopReachabilityResume()
        DispatchQueue.main.async {
            guard !self.busy, !self.pendingFiles.isEmpty else { return }
            self.statusText = "Phone found. Resuming..."
            self.sendPending()
        }
    }

    private func send(files: [LocalTransferFile], clearWhenDone: Bool) {
        guard !busy else {
            statusText = "Wait for this transfer to finish"
            return
        }
        guard let pairing = PairStore.load() else {
            statusText = "Pair your phone first"
            return
        }
        guard !files.isEmpty else {
            statusText = "Drop up to \(Self.maxFiles) files"
            return
        }

        stopReachabilityResume()
        let transferID = beginOutgoingTransfer()
        let transferIDs = Dictionary(uniqueKeysWithValues: files.map { ($0.id, UUID().uuidString) })
        start()
        NotchController.shared.revealFiles(seconds: 6)
        busy = true
        transferDirection = .sending
        progress = 0
        activeOutgoingFileIDs = Set(files.map(\.id))
        lastReceivedFiles = []
        lastReceivedDeviceName = ""
        statusText = "Finding phone on Wi-Fi..."
        startFileSendAttempt(files: files, transferIDs: transferIDs, pairing: pairing,
                             clearWhenDone: clearWhenDone, attempt: 0, transferID: transferID)
    }

    private func startFileSendAttempt(files: [LocalTransferFile], transferIDs: [String: String],
                                      pairing: Pairing, clearWhenDone: Bool, attempt: Int, transferID: UUID) {
        let delay: TimeInterval = attempt == 0 ? Self.initialFileSendDelay : Self.retryFileSendDelayStep * Double(attempt)
        queue.asyncAfter(deadline: .now() + delay) {
            guard self.isOutgoingTransferCurrent(transferID) else { return }
            if attempt == 0, let endpoint = self.peerEndpoint {
                self.openAndSend(files: files, transferIDs: transferIDs, endpoint: endpoint,
                                 pairing: pairing, clearWhenDone: clearWhenDone, attempt: attempt,
                                 transferID: transferID)
            } else {
                DispatchQueue.main.async {
                    self.statusText = attempt == 0 ? "Scanning local Wi-Fi..." : "Retrying local link (\(attempt)/\(Self.maxFileSendRetries))..."
                }
                self.findPeerEndpoint(pairing: pairing) { endpoint in
                    guard self.isOutgoingTransferCurrent(transferID) else { return }
                    guard let endpoint else {
                        if attempt < Self.maxFileSendRetries {
                            self.startFileSendAttempt(files: files, transferIDs: transferIDs,
                                                      pairing: pairing, clearWhenDone: clearWhenDone,
                                                    attempt: attempt + 1, transferID: transferID)
                        } else {
                            self.finishSend(success: false,
                                            message: Self.transferReachabilityMessage,
                                            clearWhenDone: clearWhenDone, transferID: transferID,
                                            filesInTransfer: files)
                        }
                        return
                    }
                    self.peerEndpoint = endpoint
                    self.openAndSend(files: files, transferIDs: transferIDs, endpoint: endpoint,
                                     pairing: pairing, clearWhenDone: clearWhenDone, attempt: attempt,
                                     transferID: transferID)
                }
            }
        }
    }

    private func openAndSend(files: [LocalTransferFile], transferIDs: [String: String], endpoint: NWEndpoint,
                             pairing: Pairing, clearWhenDone: Bool, attempt: Int, transferID: UUID) {
        guard isOutgoingTransferCurrent(transferID) else { return }
        let connection = NWConnection(to: endpoint, using: .tcp)
        setActiveOutboundConnection(connection)
        let stateLock = NSLock()
        var settled = false
        func settle(_ block: () -> Void) {
            stateLock.lock()
            if settled {
                stateLock.unlock()
                return
            }
            settled = true
            stateLock.unlock()
            block()
        }
        let timeout = Self.fileConnectTimeout + (Double(attempt) * 0.35)
        let timeoutWork = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard self.isOutgoingTransferCurrent(transferID) else { return }
            settle {
                connection.cancel()
                self.clearActiveOutboundConnection(connection)
                self.peerEndpoint = nil
                self.clearCachedPeerEndpoint(roomId: pairing.roomId)
                self.retryOrFail(files: files, transferIDs: transferIDs, pairing: pairing,
                                 clearWhenDone: clearWhenDone, attempt: attempt,
                                 message: "Send timed out", transferID: transferID)
            }
        }
        queue.asyncAfter(deadline: .now() + timeout, execute: timeoutWork)
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            guard self.isOutgoingTransferCurrent(transferID) else {
                connection.cancel()
                self.clearActiveOutboundConnection(connection)
                return
            }
            switch state {
            case .ready:
                settle {
                    timeoutWork.cancel()
                    self.cachePeerEndpoint(endpoint, roomId: pairing.roomId)
                    self.sendTransfer(files: files, transferIDs: transferIDs, pairing: pairing, on: connection,
                                      clearWhenDone: clearWhenDone, attempt: attempt, transferID: transferID)
                }
            case .failed(let error):
                settle {
                    timeoutWork.cancel()
                    connection.cancel()
                    self.clearActiveOutboundConnection(connection)
                    self.peerEndpoint = nil
                    self.clearCachedPeerEndpoint(roomId: pairing.roomId)
                    self.retryOrFail(files: files, transferIDs: transferIDs, pairing: pairing,
                                     clearWhenDone: clearWhenDone, attempt: attempt,
                                     message: "Send failed: \(error.localizedDescription)", transferID: transferID)
                }
            case .cancelled:
                settle {
                    timeoutWork.cancel()
                    self.clearActiveOutboundConnection(connection)
                }
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    private func openAndSendPayload(_ payload: LocalPayload, endpoint: NWEndpoint, pairing: Pairing,
                                    requireAck: Bool, timeout: TimeInterval,
                                    completion: @escaping (Bool) -> Void) {
        let connection = NWConnection(to: endpoint, using: .tcp)
        let lock = NSLock()
        var completed = false

        func finish(_ ok: Bool) {
            lock.lock()
            let shouldFinish = !completed
            if shouldFinish { completed = true }
            lock.unlock()
            guard shouldFinish else { return }
            connection.cancel()
            DispatchQueue.main.async { completion(ok) }
        }

        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.cachePeerEndpoint(endpoint, roomId: pairing.roomId)
                self.sendPayload(payload, pairing: pairing, on: connection, requireAck: requireAck, completion: finish)
            case .failed:
                finish(false)
            case .cancelled:
                break
            default:
                break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + timeout) {
            finish(false)
        }
    }

    private func sendPayload(_ payload: LocalPayload, pairing: Pairing, on connection: NWConnection,
                             requireAck: Bool, completion: @escaping (Bool) -> Void) {
        let totalBytes = Int64(payload.bytes.count)
        guard let auth = RayClipCrypto.fileTransferAuth(
            roomId: pairing.roomId,
            sourceDeviceId: PairStore.deviceId,
            sourceDeviceName: PairStore.deviceName,
            fileCount: 1,
            totalBytes: totalBytes,
            keyBase64url: pairing.roomKey
        ) else {
            completion(false)
            return
        }
        let header = TransferHeader(
            protocolVersion: 1,
            roomId: pairing.roomId,
            sourceDeviceId: PairStore.deviceId,
            sourceDeviceName: PairStore.deviceName,
            fileCount: 1,
            totalBytes: totalBytes,
            auth: auth,
            fileResume: nil,
            binaryChunks: nil
        )
        let metadata = TransferFileMetadata(
            name: payload.name,
            size: totalBytes,
            mimeType: payload.mimeType,
            kind: payload.kind,
            sentAtMs: payload.sentAtMs
        )
        guard let headerData = try? JSONEncoder().encode(header),
              let metadataData = try? JSONEncoder().encode(metadata),
              let encryptedMetadata = RayClipCrypto.encryptData(metadataData, keyBase64url: pairing.roomKey),
              let encryptedMetadataData = encryptedMetadata.data(using: .utf8) else {
            completion(false)
            return
        }

        sendFrame(headerData, on: connection) { ok in
            guard ok else { completion(false); return }
            self.sendFrame(encryptedMetadataData, on: connection) { ok in
                guard ok else { completion(false); return }
                self.sendPayloadChunks(payload.bytes, offset: 0, pairing: pairing, on: connection) { ok in
                    guard ok else { completion(false); return }
                    guard requireAck else { completion(true); return }
                    self.receiveFrame(on: connection) { ackData in
                        guard let ackData,
                              let obj = try? JSONSerialization.jsonObject(with: ackData) as? [String: Any],
                              obj["ok"] as? Bool == true else {
                            completion(false)
                            return
                        }
                        completion(true)
                    }
                }
            }
        }
    }

    private func sendPayloadChunks(_ bytes: Data, offset: Int, pairing: Pairing, on connection: NWConnection,
                                   completion: @escaping (Bool) -> Void) {
        if offset >= bytes.count {
            completion(true)
            return
        }
        let end = min(offset + Self.chunkSize, bytes.count)
        let chunk = bytes.subdata(in: offset..<end)
        guard let encrypted = RayClipCrypto.encryptData(chunk, keyBase64url: pairing.roomKey),
              let encryptedData = encrypted.data(using: .utf8) else {
            completion(false)
            return
        }
        sendFrame(encryptedData, on: connection) { ok in
            guard ok else {
                completion(false)
                return
            }
            self.sendPayloadChunks(bytes, offset: end, pairing: pairing, on: connection, completion: completion)
        }
    }

    private func sendTransfer(files: [LocalTransferFile], transferIDs: [String: String], pairing: Pairing,
                              on connection: NWConnection, clearWhenDone: Bool, attempt: Int, transferID: UUID) {
        guard isOutgoingTransferCurrent(transferID) else {
            connection.cancel()
            clearActiveOutboundConnection(connection)
            return
        }
        let totalBytes = files.reduce(Int64(0)) { $0 + $1.size }
        guard let auth = RayClipCrypto.fileTransferAuth(
            roomId: pairing.roomId,
            sourceDeviceId: PairStore.deviceId,
            sourceDeviceName: PairStore.deviceName,
            fileCount: files.count,
            totalBytes: totalBytes,
            keyBase64url: pairing.roomKey
        ) else {
            finishSend(success: false, message: "Could not prepare files",
                       clearWhenDone: clearWhenDone, transferID: transferID,
                       filesInTransfer: files)
            connection.cancel()
            clearActiveOutboundConnection(connection)
            return
        }
        let header = TransferHeader(
            protocolVersion: 2,
            roomId: pairing.roomId,
            sourceDeviceId: PairStore.deviceId,
            sourceDeviceName: PairStore.deviceName,
            fileCount: files.count,
            totalBytes: totalBytes,
            auth: auth,
            fileResume: true,
            binaryChunks: true
        )
        guard let headerData = try? JSONEncoder().encode(header) else {
            retryOrFail(files: files, transferIDs: transferIDs, pairing: pairing,
                        clearWhenDone: clearWhenDone, attempt: attempt,
                        message: "Could not prepare files", transferID: transferID)
            connection.cancel()
            clearActiveOutboundConnection(connection)
            return
        }

        sendFrame(headerData, on: connection) { ok in
            guard self.isOutgoingTransferCurrent(transferID) else {
                connection.cancel()
                self.clearActiveOutboundConnection(connection)
                return
            }
            guard ok else {
                connection.cancel()
                self.retryOrFail(files: files, transferIDs: transferIDs, pairing: pairing,
                                 clearWhenDone: clearWhenDone, attempt: attempt, message: "Send failed",
                                 transferID: transferID)
                return
            }
            self.sendFile(at: 0, files: files, totalBytes: totalBytes, sentBytes: 0,
                          transferIDs: transferIDs, pairing: pairing, on: connection,
                          clearWhenDone: clearWhenDone, attempt: attempt, transferID: transferID)
        }
    }

    private func sendFile(at index: Int, files: [LocalTransferFile], totalBytes: Int64,
                          sentBytes: Int64, transferIDs: [String: String], pairing: Pairing,
                          on connection: NWConnection, clearWhenDone: Bool, attempt: Int, transferID: UUID) {
        guard isOutgoingTransferCurrent(transferID) else {
            connection.cancel()
            clearActiveOutboundConnection(connection)
            return
        }
        guard index < files.count else {
            connection.cancel()
            clearActiveOutboundConnection(connection)
            finishSend(success: true,
                       message: files.count == 1 ? "Sent \(files[0].name)" : "Sent \(files.count) files",
                       clearWhenDone: clearWhenDone, transferID: transferID,
                       filesInTransfer: files)
            return
        }

        let file = files[index]
        let transferId = transferIDs[file.id] ?? UUID().uuidString
        let metadata = TransferFileMetadata(name: file.name, size: file.size,
                                            mimeType: Self.mimeType(for: file.url),
                                            kind: "file", transferId: transferId,
                                            relativePath: file.relativePath)
        guard let metadataData = try? JSONEncoder().encode(metadata),
              let encryptedMetadata = RayClipCrypto.encryptData(metadataData, keyBase64url: pairing.roomKey),
              let encryptedMetadataData = encryptedMetadata.data(using: .utf8) else {
            connection.cancel()
            retryOrFail(files: files, transferIDs: transferIDs, pairing: pairing,
                        clearWhenDone: clearWhenDone, attempt: attempt,
                        message: "Could not read \(file.name)", transferID: transferID)
            return
        }

        sendFrame(encryptedMetadataData, on: connection) { ok in
            guard self.isOutgoingTransferCurrent(transferID) else {
                connection.cancel()
                self.clearActiveOutboundConnection(connection)
                return
            }
            guard ok else {
                connection.cancel()
                self.retryOrFail(files: files, transferIDs: transferIDs, pairing: pairing,
                                 clearWhenDone: clearWhenDone, attempt: attempt, message: "Send failed",
                                 transferID: transferID)
                return
            }
            self.receiveFrame(on: connection) { resumeData in
                guard self.isOutgoingTransferCurrent(transferID) else {
                    connection.cancel()
                    self.clearActiveOutboundConnection(connection)
                    return
                }
                guard let resumeData,
                      let obj = try? JSONSerialization.jsonObject(with: resumeData) as? [String: Any],
                      let resumeOffset = obj["resumeOffset"] as? Int64,
                      resumeOffset >= 0, resumeOffset <= file.size,
                      let handle = try? FileHandle(forReadingFrom: file.url) else {
                    connection.cancel()
                    self.retryOrFail(files: files, transferIDs: transferIDs, pairing: pairing,
                                     clearWhenDone: clearWhenDone, attempt: attempt,
                                     message: "Could not resume \(file.name)", transferID: transferID)
                    return
                }
                if resumeOffset > 0 {
                    try? handle.seek(toOffset: UInt64(resumeOffset))
                }
                DispatchQueue.main.async {
                    self.statusText = self.fileProgressStatus(
                        index: index,
                        count: files.count,
                        action: resumeOffset > 0 ? "Resuming" : "Sending",
                        name: file.name
                    )
                    let ratio = totalBytes == 0 ? 1 : Double(sentBytes + resumeOffset) / Double(totalBytes)
                    self.progress = max(0, min(1, ratio))
                }
                self.sendChunks(from: handle, file: file, fileOffset: resumeOffset, files: files,
                                fileIndex: index, totalBytes: totalBytes, sentBytes: sentBytes + resumeOffset,
                                transferIDs: transferIDs, pairing: pairing, on: connection,
                                clearWhenDone: clearWhenDone, attempt: attempt, transferID: transferID)
            }
        }
    }

    private func sendChunks(from handle: FileHandle, file: LocalTransferFile, fileOffset: Int64,
                            files: [LocalTransferFile], fileIndex: Int, totalBytes: Int64,
                            sentBytes: Int64, transferIDs: [String: String], pairing: Pairing,
                            on connection: NWConnection, clearWhenDone: Bool, attempt: Int, transferID: UUID) {
        guard isOutgoingTransferCurrent(transferID) else {
            try? handle.close()
            connection.cancel()
            clearActiveOutboundConnection(connection)
            return
        }
        if fileOffset >= file.size {
            try? handle.close()
            receiveFrame(on: connection) { ackData in
                guard self.isOutgoingTransferCurrent(transferID) else {
                    connection.cancel()
                    self.clearActiveOutboundConnection(connection)
                    return
                }
                guard let ackData,
                      let obj = try? JSONSerialization.jsonObject(with: ackData) as? [String: Any],
                      obj["ok"] as? Bool == true else {
                    connection.cancel()
                    self.retryOrFail(files: files, transferIDs: transferIDs, pairing: pairing,
                                     clearWhenDone: clearWhenDone, attempt: attempt,
                                     message: "Transfer interrupted", transferID: transferID)
                    return
                }
                self.sendFile(at: fileIndex + 1, files: files, totalBytes: totalBytes,
                              sentBytes: sentBytes + (file.size - fileOffset), transferIDs: transferIDs,
                              pairing: pairing, on: connection, clearWhenDone: clearWhenDone,
                              attempt: attempt, transferID: transferID)
            }
            return
        }

        let remaining = Int(min(Int64(Self.chunkSize), file.size - fileOffset))
        guard let chunk = try? handle.read(upToCount: remaining), !chunk.isEmpty,
              let encryptedData = RayClipCrypto.encryptCombinedData(chunk, keyBase64url: pairing.roomKey) else {
            try? handle.close()
            connection.cancel()
            retryOrFail(files: files, transferIDs: transferIDs, pairing: pairing,
                        clearWhenDone: clearWhenDone, attempt: attempt,
                        message: "Could not read \(file.name)", transferID: transferID)
            return
        }

        sendFrame(encryptedData, on: connection) { ok in
            guard self.isOutgoingTransferCurrent(transferID) else {
                try? handle.close()
                connection.cancel()
                self.clearActiveOutboundConnection(connection)
                return
            }
            guard ok else {
                try? handle.close()
                connection.cancel()
                self.retryOrFail(files: files, transferIDs: transferIDs, pairing: pairing,
                                 clearWhenDone: clearWhenDone, attempt: attempt, message: "Send failed",
                                 transferID: transferID)
                return
            }
            let nextFileOffset = fileOffset + Int64(chunk.count)
            let nextSent = sentBytes + Int64(chunk.count)
            DispatchQueue.main.async {
                self.statusText = self.fileProgressStatus(
                    index: fileIndex,
                    count: files.count,
                    action: "Sending",
                    name: file.name
                )
                let ratio = totalBytes == 0 ? 1 : Double(nextSent) / Double(totalBytes)
                self.progress = max(0, min(1, ratio))
            }
            self.sendChunks(from: handle, file: file, fileOffset: nextFileOffset,
                            files: files, fileIndex: fileIndex, totalBytes: totalBytes,
                            sentBytes: nextSent, transferIDs: transferIDs, pairing: pairing, on: connection,
                            clearWhenDone: clearWhenDone, attempt: attempt, transferID: transferID)
        }
    }

    private func retryOrFail(files: [LocalTransferFile], transferIDs: [String: String], pairing: Pairing,
                             clearWhenDone: Bool, attempt: Int, message: String, transferID: UUID) {
        guard isOutgoingTransferCurrent(transferID) else { return }
        guard attempt < Self.maxFileSendRetries else {
            let normalized = message.lowercased()
            let fileIssue = normalized.contains("could not read") || normalized.contains("could not prepare")
            finishSend(success: false,
                       message: fileIssue ? message : Self.transferReachabilityMessage,
                       clearWhenDone: clearWhenDone, transferID: transferID,
                       filesInTransfer: files)
            return
        }
        peerEndpoint = nil
        clearCachedPeerEndpoint(roomId: pairing.roomId)
        let nextAttempt = attempt + 1
        DispatchQueue.main.async {
            self.statusText = "Reconnecting (\(nextAttempt)/\(Self.maxFileSendRetries))..."
        }
        startFileSendAttempt(files: files, transferIDs: transferIDs, pairing: pairing,
                             clearWhenDone: clearWhenDone, attempt: nextAttempt, transferID: transferID)
    }

    private func fileProgressStatus(index: Int, count: Int, action: String, name: String) -> String {
        count == 1 ? "\(action) \(name)" : "\(action) \(index + 1)/\(count): \(name)"
    }

    private func finishSend(success: Bool, message: String, clearWhenDone: Bool, transferID: UUID,
                            filesInTransfer: [LocalTransferFile] = []) {
        guard isOutgoingTransferCurrent(transferID) else { return }
        clearActiveOutboundConnection()
        DispatchQueue.main.async {
            self.busy = false
            self.transferDirection = .idle
            self.activeOutgoingFileIDs = []
            self.progress = nil
            let savedForRetry = (!success && !clearWhenDone)
                ? self.saveFilesForRetry(filesInTransfer)
                : 0
            if success && clearWhenDone {
                self.pendingFiles = []
            }
            self.mergeQueuedIntoPending()
            if !success {
                if savedForRetry > 0 {
                    self.statusText = savedForRetry == 1
                        ? "Send failed — 1 file saved for retry"
                        : "Send failed — \(savedForRetry) files saved for retry"
                } else {
                    self.statusText = message
                }
            } else if !self.pendingFiles.isEmpty {
                self.statusText = self.selectionStatus(for: self.pendingFiles.count)
            } else if !self.queuedFiles.isEmpty {
                let label = self.queuedFiles.count == 1 ? "1 file queued for next send" : "\(self.queuedFiles.count) files queued for next send"
                self.statusText = label
            } else {
                self.statusText = message
            }
            let shouldAutoSendNext = success && clearWhenDone && self.autoSendOnDropEnabled && !self.pendingFiles.isEmpty
            let shouldResumeWhenReachable = !success &&
                message == Self.transferReachabilityMessage &&
                !self.pendingFiles.isEmpty
            if success {
                self.stopReachabilityResume()
                let wasExpanded = NotchController.shared.expanded
                NotchController.shared.revealFiles(seconds: 3.2)
                let delay = wasExpanded ? 0 : Self.completionFeedbackDelay
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    self.sendCompletionToken = self.sendCompletionToken == Int.max ? 0 : self.sendCompletionToken + 1
                }
                if shouldAutoSendNext {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.28) {
                        guard self.autoSendOnDropEnabled, !self.busy, !self.pendingFiles.isEmpty else { return }
                        self.sendPending()
                    }
                }
            } else if shouldResumeWhenReachable {
                self.startReachabilityResume()
            } else {
                self.stopReachabilityResume()
            }
            self.persistStagedState()
            if !success {
                NotchController.shared.revealFiles(seconds: 5)
            }
        }
    }

    private func saveFilesForRetry(_ files: [LocalTransferFile]) -> Int {
        guard !files.isEmpty else { return 0 }
        var seen = Set((pendingFiles + queuedFiles).map(\.id))
        var added = 0
        for file in files {
            guard seen.insert(file.id).inserted else { continue }
            guard queuedFiles.count < Self.maxFiles else { break }
            queuedFiles.append(file)
            added += 1
        }
        return added
    }

    private func persistStagedState() {
        let paths = Array(Set((pendingFiles + queuedFiles).map { $0.url.path })).sorted()
        let defaults = UserDefaults.standard
        if paths.isEmpty {
            defaults.removeObject(forKey: Self.stagedPathsDefaultsKey)
            return
        }
        defaults.set(paths, forKey: Self.stagedPathsDefaultsKey)
    }

    private func restoreStagedState() {
        let defaults = UserDefaults.standard
        let paths = defaults.stringArray(forKey: Self.stagedPathsDefaultsKey) ?? []
        guard !paths.isEmpty else { return }
        let urls = paths.map { URL(fileURLWithPath: $0) }
        let restored = preparedFiles(from: urls)
        pendingFiles = restored
        queuedFiles = []
        if pendingFiles.isEmpty {
            statusText = "Drop up to \(Self.maxFiles) files"
        } else {
            statusText = selectionStatus(for: pendingFiles.count)
        }
    }

    func openReceived() {
        guard let first = lastReceivedFiles.first else { return }
        if lastReceivedFiles.count == 1 {
            NSWorkspace.shared.open(first.url)
        } else {
            NSWorkspace.shared.open(first.url.deletingLastPathComponent())
        }
    }

    private func startListener(pairing: Pairing) {
        do {
            let port = NWEndpoint.Port(rawValue: Self.fixedPort) ?? .any
            let listener = try NWListener(using: .tcp, on: port)
            listener.service = NWListener.Service(
                name: "Rayclip-\(PairStore.deviceId)",
                type: Self.serviceType,
                txtRecord: NWTXTRecord([
                    "room": pairing.roomId,
                    "device": PairStore.deviceId,
                    "name": PairStore.deviceName,
                    "v": "1"
                ])
            )
            listener.newConnectionHandler = { [weak self] connection in
                self?.receive(connection: connection)
            }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    if let p = listener.port?.rawValue {
                        self.localListenPort = p
                    } else {
                        self.localListenPort = Self.fixedPort
                    }
                    self.announceLocalPeer(pairing: pairing, immediate: true)
                case .failed:
                    self.localListenPort = Self.fixedPort
                    // Typically EADDRINUSE right after a fast user switch: the
                    // other macOS user's Rayclip hasn't released 47857 yet.
                    // Retry shortly while we're still the current listener.
                    listener.cancel()
                    self.queue.asyncAfter(deadline: .now() + 2) { [weak self] in
                        guard let self, !self.suspended, self.listener === listener,
                              let current = PairStore.load(),
                              current.roomId == pairing.roomId else { return }
                        self.listener = nil
                        self.startListener(pairing: current)
                    }
                default:
                    break
                }
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            DispatchQueue.main.async { self.statusText = "Local file receiver failed to start" }
        }
    }

    private func startBrowser(pairing: Pairing) {
        let browser = NWBrowser(for: .bonjour(type: Self.serviceType, domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            if let endpoint = results.first(where: { result in
                guard case .bonjour(let txt) = result.metadata else { return false }
                // Only the phone: skip ourselves and any other Mac sharing the room.
                return txt["room"] == pairing.roomId
                    && txt["device"] != PairStore.deviceId
                    && !PairStore.isOtherMacDevice(txt["device"])
            })?.endpoint {
                self.cachePeerEndpoint(endpoint, roomId: pairing.roomId)
                self.resumePendingFilesWhenReachable(endpoint: endpoint)
            }
        }
        browser.start(queue: queue)
        self.browser = browser
    }

    private func startPeerAnnouncements(pairing: Pairing) {
        announceTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 0.6, repeating: Self.localPeerAnnounceInterval)
        timer.setEventHandler { [weak self] in
            self?.announceLocalPeer(pairing: pairing, immediate: false)
        }
        announceTimer = timer
        timer.activate()
        announceLocalPeer(pairing: pairing, immediate: true)
    }

    private func announceLocalPeer(pairing: Pairing, immediate: Bool) {
        let addresses = Self.localIPv4Addresses()
        guard !addresses.isEmpty else { return }
        let listenPort = Int(localListenPort)
        Task {
            try? await api.postLocalPeer(
                roomId: pairing.roomId,
                token: pairing.roomToken,
                deviceId: PairStore.deviceId,
                deviceName: PairStore.deviceName,
                port: listenPort,
                addresses: addresses
            )
        }
        if immediate {
            queue.asyncAfter(deadline: .now() + Self.localPeerRefreshDelay) { [weak self] in
                guard let self else { return }
                let refreshed = Self.localIPv4Addresses()
                guard !refreshed.isEmpty else { return }
                Task {
                    try? await self.api.postLocalPeer(
                        roomId: pairing.roomId,
                        token: pairing.roomToken,
                        deviceId: PairStore.deviceId,
                        deviceName: PairStore.deviceName,
                        port: Int(self.localListenPort),
                        addresses: refreshed
                    )
                }
            }
        }
    }

    private func findPeerEndpoint(pairing: Pairing, completion: @escaping (NWEndpoint?) -> Void) {
        if let endpoint = peerEndpoint {
            completion(endpoint)
            return
        }

        let lock = NSLock()
        var finished = false
        var pending = 2

        func resolve(_ endpoint: NWEndpoint?) {
            lock.lock()
            if finished {
                lock.unlock()
                return
            }
            if let endpoint {
                finished = true
                lock.unlock()
                self.cachePeerEndpoint(endpoint, roomId: pairing.roomId)
                completion(endpoint)
                return
            }
            pending -= 1
            let done = pending <= 0
            if done { finished = true }
            lock.unlock()
            if done { completion(nil) }
        }

        findFixedPortPeer { resolve($0) }
        findServerHintPeer(pairing: pairing) { resolve($0) }
    }

    private func verifyLocalPeerReachableForDrop(pairing: Pairing, completion: @escaping (Bool) -> Void) {
        start()
        queue.async {
            if let endpoint = self.peerEndpoint {
                self.probeEndpoint(endpoint, timeout: Self.serverPeerProbeTimeout) { reachable in
                    if reachable {
                        completion(true)
                        return
                    }
                    self.peerEndpoint = nil
                    self.clearCachedPeerEndpoint(roomId: pairing.roomId)
                    self.findPeerEndpoint(pairing: pairing) { completion($0 != nil) }
                }
                return
            }

            self.findPeerEndpoint(pairing: pairing) { completion($0 != nil) }
        }
    }

    private func probeEndpoint(_ endpoint: NWEndpoint, timeout: TimeInterval,
                               completion: @escaping (Bool) -> Void) {
        let connection = NWConnection(to: endpoint, using: .tcp)
        var settled = false

        func settle(_ reachable: Bool) {
            if settled { return }
            settled = true
            connection.cancel()
            completion(reachable)
        }

        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                settle(true)
            case .failed, .cancelled:
                settle(false)
            default:
                break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + timeout) {
            settle(false)
        }
    }

    private func findServerHintPeer(pairing: Pairing, completion: @escaping (NWEndpoint?) -> Void) {
        Task {
            let peer = try? await api.fetchLocalPeer(
                roomId: pairing.roomId,
                token: pairing.roomToken,
                excludeDeviceId: PairStore.deviceId
            )
            let candidates = prioritizedHosts(peer?.addresses ?? [])
            let portValue = peer?.port ?? Int(Self.fixedPort)
            guard !candidates.isEmpty,
                  (1...65535).contains(portValue),
                  let port = NWEndpoint.Port(rawValue: UInt16(portValue)) else {
                queue.async { completion(nil) }
                return
            }
            self.probeHosts(candidates, port: port, timeout: Self.serverPeerProbeTimeout, completion: completion)
        }
    }

    private func probeHosts(_ hosts: [String], port: NWEndpoint.Port, timeout: TimeInterval,
                            completion: @escaping (NWEndpoint?) -> Void) {
        guard !hosts.isEmpty else {
            completion(nil)
            return
        }

        let lock = NSLock()
        var finished = false
        var remaining = hosts.count

        func complete(_ endpoint: NWEndpoint?) {
            lock.lock()
            if finished {
                lock.unlock()
                return
            }
            if let endpoint {
                finished = true
                lock.unlock()
                completion(endpoint)
                return
            }
            remaining -= 1
            let done = remaining <= 0
            if done { finished = true }
            lock.unlock()
            if done { completion(nil) }
        }

        for host in hosts {
            let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: port)
            let connection = NWConnection(to: endpoint, using: .tcp)
            var settled = false

            func settle(_ result: NWEndpoint?) {
                if settled { return }
                settled = true
                connection.cancel()
                complete(result)
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    settle(endpoint)
                case .failed, .cancelled:
                    settle(nil)
                default:
                    break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) {
                settle(nil)
            }
        }
    }

    private func findFixedPortPeer(completion: @escaping (NWEndpoint?) -> Void) {
        let candidates = prioritizedHosts(Self.localSubnetCandidates())
        guard !candidates.isEmpty,
              let port = NWEndpoint.Port(rawValue: Self.fixedPort) else {
            completion(nil)
            return
        }

        let lock = NSLock()
        var finished = false
        var remaining = candidates.count

        func complete(_ endpoint: NWEndpoint?) {
            lock.lock()
            if finished {
                lock.unlock()
                return
            }
            if let endpoint {
                finished = true
                lock.unlock()
                completion(endpoint)
                return
            }
            remaining -= 1
            let done = remaining <= 0
            if done { finished = true }
            lock.unlock()
            if done { completion(nil) }
        }

        for candidate in candidates {
            let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(candidate), port: port)
            let connection = NWConnection(to: endpoint, using: .tcp)
            var settled = false

            func settle(_ endpoint: NWEndpoint?) {
                if settled { return }
                settled = true
                connection.cancel()
                complete(endpoint)
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    settle(endpoint)
                case .failed, .cancelled:
                    settle(nil)
                default:
                    break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + Self.fixedPortProbeTimeout) {
                settle(nil)
            }
        }
    }

    private func receive(connection: NWConnection) {
        setActiveIncomingConnection(connection)
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.receiveHeader(on: connection)
            case .failed:
                connection.cancel()
                self.clearActiveIncomingConnection(connection)
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    private func receiveHeader(on connection: NWConnection) {
        receiveFrame(on: connection) { data in
            guard let data,
                  let header = try? JSONDecoder().decode(TransferHeader.self, from: data),
                  let pairing = PairStore.load(),
                  header.roomId == pairing.roomId,
                  header.sourceDeviceId != PairStore.deviceId,
                  !PairStore.isOtherMacDevice(header.sourceDeviceId),
                  header.fileCount > 0,
                  header.fileCount <= Self.maxFiles,
                  header.auth == RayClipCrypto.fileTransferAuth(
                    roomId: header.roomId,
                    sourceDeviceId: header.sourceDeviceId,
                    sourceDeviceName: header.sourceDeviceName,
                    fileCount: header.fileCount,
                    totalBytes: header.totalBytes,
                    keyBase64url: pairing.roomKey
                  ) else {
                connection.cancel()
                self.clearActiveIncomingConnection(connection)
                return
            }
            DispatchQueue.main.async {
                self.busy = true
                self.transferDirection = .receiving
                self.progress = 0
                self.statusText = "Receiving from \(header.sourceDeviceName)"
                self.pendingFiles = []
                self.lastReceivedFiles = []
                self.lastReceivedDeviceName = header.sourceDeviceName
            }
            self.receiveFile(index: 0, header: header, receivedBytes: 0,
                             pairing: pairing, on: connection, saved: [],
                             resumeCapable: header.fileResume == true)
        }
    }

    private func receiveFile(index: Int, header: TransferHeader, receivedBytes: Int64,
                             pairing: Pairing, on connection: NWConnection, saved: [URL],
                             resumeCapable: Bool) {
        guard index < header.fileCount else {
            connection.cancel()
            clearActiveIncomingConnection(connection)
            DispatchQueue.main.async {
                self.busy = false
                self.transferDirection = .idle
                self.progress = nil
                self.lastReceivedFiles = self.preparedFiles(from: saved)
                self.lastReceivedDeviceName = header.sourceDeviceName
                self.statusText = saved.count == 1 ? "File received from \(header.sourceDeviceName)" : "\(saved.count) files received from \(header.sourceDeviceName)"
                DownloadsManager.shared.refresh()
                NotchController.shared.revealFiles(seconds: Self.fileReceivedRevealSeconds)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    NotchController.shared.playIncomingFeedback()
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
            }
            return
        }

        receiveFrame(on: connection) { data in
            guard let data,
                  let encrypted = String(data: data, encoding: .utf8),
                  let metadataData = RayClipCrypto.decryptToData(encrypted, keyBase64url: pairing.roomKey),
                  let metadata = try? JSONDecoder().decode(TransferFileMetadata.self, from: metadataData) else {
                self.finishIncomingFailure("Could not receive file", connection: connection)
                return
            }

            if metadata.kind == "screenshot" {
                guard header.fileCount == 1, metadata.size <= Self.maxScreenshotBytes else {
                    self.finishIncomingFailure("Could not receive screenshot", connection: connection)
                    return
                }
                self.receiveScreenshotChunks(for: metadata, buffer: Data(), fileOffset: 0,
                                             header: header, pairing: pairing, on: connection)
                return
            }

            if metadata.kind == "clipboard" {
                guard header.fileCount == 1, metadata.size <= Self.maxClipboardBytes else {
                    self.finishIncomingFailure("Could not receive clipboard", connection: connection)
                    return
                }
                self.receiveClipboardChunks(for: metadata, buffer: Data(), fileOffset: 0,
                                            header: header, pairing: pairing, on: connection)
                return
            }

            if resumeCapable, let transferId = metadata.transferId?.nilIfEmpty {
                self.receiveResumableFile(metadata: metadata, transferId: transferId,
                                          index: index, header: header, receivedBytes: receivedBytes,
                                          pairing: pairing, on: connection, saved: saved,
                                          resumeCapable: resumeCapable,
                                          binaryChunks: header.binaryChunks == true)
                return
            }

            guard let output = self.outputURL(for: metadata.name, relativePath: metadata.relativePath),
                  FileManager.default.createFile(atPath: output.path, contents: nil),
                  let handle = try? FileHandle(forWritingTo: output) else {
                self.finishIncomingFailure("Could not receive file", connection: connection)
                return
            }
            DispatchQueue.main.async { NotchController.shared.revealFiles(seconds: 6) }
            self.receiveChunks(for: metadata, output: output, handle: handle, fileOffset: 0,
                               index: index, header: header, receivedBytes: receivedBytes,
                               pairing: pairing, on: connection, saved: saved,
                               resumeCapable: resumeCapable,
                               binaryChunks: header.binaryChunks == true)
        }
    }

    private func receiveResumableFile(metadata: TransferFileMetadata, transferId: String, index: Int,
                                      header: TransferHeader, receivedBytes: Int64, pairing: Pairing,
                                      on connection: NWConnection, saved: [URL], resumeCapable: Bool,
                                      binaryChunks: Bool) {
        guard let partURL = partialFileURL(for: transferId),
              let resumeOffset = preparePartialFile(at: partURL, expectedSize: metadata.size) else {
            finishIncomingFailure("Could not prepare transfer", connection: connection)
            return
        }
        setActiveIncomingPartialURL(partURL)

        let resumeData = try? JSONSerialization.data(withJSONObject: ["resumeOffset": resumeOffset])
        guard let resumeData else {
            finishIncomingFailure("Could not resume transfer", connection: connection)
            return
        }

        sendFrame(resumeData, on: connection) { ok in
            guard ok, let handle = try? FileHandle(forWritingTo: partURL) else {
                self.finishIncomingFailure("Could not resume transfer", connection: connection)
                return
            }
            if resumeOffset > 0 {
                try? handle.seek(toOffset: UInt64(resumeOffset))
            } else {
                try? handle.truncate(atOffset: 0)
            }
            self.receiveResumableChunks(for: metadata, partURL: partURL, handle: handle,
                                        fileOffset: resumeOffset, index: index, header: header,
                                        receivedBytes: receivedBytes + resumeOffset, pairing: pairing,
                                        on: connection, saved: saved, resumeCapable: resumeCapable,
                                        binaryChunks: binaryChunks)
        }
    }

    private func receiveResumableChunks(for metadata: TransferFileMetadata, partURL: URL, handle: FileHandle,
                                        fileOffset: Int64, index: Int, header: TransferHeader,
                                        receivedBytes: Int64, pairing: Pairing, on connection: NWConnection,
                                        saved: [URL], resumeCapable: Bool, binaryChunks: Bool) {
        if fileOffset >= metadata.size {
            try? handle.close()
            guard let output = outputURL(for: metadata.name, relativePath: metadata.relativePath) else {
                finishIncomingFailure("Could not save file", connection: connection)
                return
            }
            do {
                try FileManager.default.moveItem(at: partURL, to: output)
                self.setActiveIncomingPartialURL(nil)
            } catch {
                finishIncomingFailure("Could not save \(metadata.name)", connection: connection)
                return
            }

            let ack = #"{"ok":true}"#.data(using: .utf8) ?? Data()
            sendFrame(ack, on: connection) { _ in
                DispatchQueue.main.async { NotchController.shared.revealFiles(seconds: 6) }
                self.receiveFile(index: index + 1, header: header, receivedBytes: receivedBytes,
                                 pairing: pairing, on: connection, saved: saved + [output],
                                 resumeCapable: resumeCapable)
            }
            return
        }

        receiveFrame(on: connection) { data in
            guard let data,
                  let chunk = self.decryptTransferChunk(data, binaryChunks: binaryChunks, pairing: pairing) else {
                try? handle.close()
                self.finishIncomingFailure("Could not decrypt file", connection: connection)
                return
            }
            let nextOffset = fileOffset + Int64(chunk.count)
            guard nextOffset <= metadata.size else {
                try? handle.close()
                self.finishIncomingFailure("Could not receive \(metadata.name)", connection: connection)
                return
            }
            handle.write(chunk)
            let nextReceived = receivedBytes + Int64(chunk.count)
            DispatchQueue.main.async {
                self.statusText = fileOffset > 0 ? "Resuming \(metadata.name)" : "Receiving \(metadata.name)"
                let ratio = header.totalBytes == 0 ? 1 : Double(nextReceived) / Double(header.totalBytes)
                self.progress = max(0, min(1, ratio))
            }
            self.receiveResumableChunks(for: metadata, partURL: partURL, handle: handle, fileOffset: nextOffset,
                                        index: index, header: header, receivedBytes: nextReceived, pairing: pairing,
                                        on: connection, saved: saved, resumeCapable: resumeCapable,
                                        binaryChunks: binaryChunks)
        }
    }

    private func receiveScreenshotChunks(for metadata: TransferFileMetadata, buffer: Data,
                                         fileOffset: Int64, header: TransferHeader,
                                         pairing: Pairing, on connection: NWConnection) {
        if fileOffset >= metadata.size {
            let ack = #"{"ok":true}"#.data(using: .utf8) ?? Data()
            sendFrame(ack, on: connection) { _ in connection.cancel() }
            clearActiveIncomingConnection(connection)
            DispatchQueue.main.async {
                self.busy = false
                self.transferDirection = .idle
                self.progress = nil
                self.statusText = "Screenshot received from \(header.sourceDeviceName)"
                self.pendingFiles = []
                self.lastReceivedFiles = []
                self.lastReceivedDeviceName = header.sourceDeviceName
                Task { @MainActor in
                    SyncManager.shared.receiveLocalScreenshot(
                        data: buffer,
                        contentType: metadata.mimeType,
                        deviceName: header.sourceDeviceName
                    )
                }
            }
            return
        }

        receiveFrame(on: connection) { data in
            guard let data,
                  let encrypted = String(data: data, encoding: .utf8),
                  let chunk = RayClipCrypto.decryptToData(encrypted, keyBase64url: pairing.roomKey) else {
                self.finishIncomingFailure("Could not decrypt screenshot", connection: connection)
                return
            }
            let nextOffset = fileOffset + Int64(chunk.count)
            guard nextOffset <= metadata.size, nextOffset <= Self.maxScreenshotBytes else {
                self.finishIncomingFailure("Could not receive screenshot", connection: connection)
                return
            }
            var nextBuffer = buffer
            nextBuffer.append(chunk)
            DispatchQueue.main.async {
                self.statusText = "Receiving screenshot"
                let ratio = header.totalBytes == 0 ? 1 : Double(nextOffset) / Double(header.totalBytes)
                self.progress = max(0, min(1, ratio))
            }
            self.receiveScreenshotChunks(for: metadata, buffer: nextBuffer, fileOffset: nextOffset,
                                         header: header, pairing: pairing, on: connection)
        }
    }

    private func receiveClipboardChunks(for metadata: TransferFileMetadata, buffer: Data,
                                        fileOffset: Int64, header: TransferHeader,
                                        pairing: Pairing, on connection: NWConnection) {
        if fileOffset >= metadata.size {
            guard let text = String(data: buffer, encoding: .utf8), !text.isEmpty else {
                finishIncomingFailure("Could not decode clipboard", connection: connection)
                return
            }
            let ack = #"{"ok":true}"#.data(using: .utf8) ?? Data()
            sendFrame(ack, on: connection) { _ in connection.cancel() }
            clearActiveIncomingConnection(connection)
            DispatchQueue.main.async {
                self.busy = false
                self.transferDirection = .idle
                self.progress = nil
                self.statusText = "Clipboard received from \(header.sourceDeviceName)"
                self.pendingFiles = []
                self.lastReceivedFiles = []
                self.lastReceivedDeviceName = header.sourceDeviceName
                Task { @MainActor in
                    SyncManager.shared.receiveLocalClipboard(
                        text: text,
                        deviceName: header.sourceDeviceName,
                        sourceDeviceId: header.sourceDeviceId,
                        sentAtMs: metadata.sentAtMs
                    )
                }
            }
            return
        }

        receiveFrame(on: connection) { data in
            guard let data,
                  let encrypted = String(data: data, encoding: .utf8),
                  let chunk = RayClipCrypto.decryptToData(encrypted, keyBase64url: pairing.roomKey) else {
                self.finishIncomingFailure("Could not decrypt clipboard", connection: connection)
                return
            }
            let nextOffset = fileOffset + Int64(chunk.count)
            guard nextOffset <= metadata.size, nextOffset <= Self.maxClipboardBytes else {
                self.finishIncomingFailure("Could not receive clipboard", connection: connection)
                return
            }
            var nextBuffer = buffer
            nextBuffer.append(chunk)
            DispatchQueue.main.async {
                self.statusText = "Receiving clipboard"
                let ratio = header.totalBytes == 0 ? 1 : Double(nextOffset) / Double(header.totalBytes)
                self.progress = max(0, min(1, ratio))
            }
            self.receiveClipboardChunks(for: metadata, buffer: nextBuffer, fileOffset: nextOffset,
                                        header: header, pairing: pairing, on: connection)
        }
    }

    private func receiveChunks(for metadata: TransferFileMetadata, output: URL, handle: FileHandle,
                               fileOffset: Int64, index: Int, header: TransferHeader,
                               receivedBytes: Int64, pairing: Pairing, on connection: NWConnection,
                               saved: [URL], resumeCapable: Bool, binaryChunks: Bool) {
        if fileOffset >= metadata.size {
            try? handle.close()
            receiveFile(index: index + 1, header: header, receivedBytes: receivedBytes,
                        pairing: pairing, on: connection, saved: saved + [output],
                        resumeCapable: resumeCapable)
            return
        }

        receiveFrame(on: connection) { data in
            guard let data,
                  let chunk = self.decryptTransferChunk(data, binaryChunks: binaryChunks, pairing: pairing) else {
                try? handle.close()
                try? FileManager.default.removeItem(at: output)
                self.finishIncomingFailure("Could not decrypt file", connection: connection)
                return
            }
            let nextOffset = fileOffset + Int64(chunk.count)
            guard nextOffset <= metadata.size else {
                try? handle.close()
                try? FileManager.default.removeItem(at: output)
                self.finishIncomingFailure("Could not receive \(metadata.name)", connection: connection)
                return
            }
            handle.write(chunk)
            let nextReceived = receivedBytes + Int64(chunk.count)
            DispatchQueue.main.async {
                self.statusText = "Receiving \(metadata.name)"
                let ratio = header.totalBytes == 0 ? 1 : Double(nextReceived) / Double(header.totalBytes)
                self.progress = max(0, min(1, ratio))
            }
            self.receiveChunks(for: metadata, output: output, handle: handle,
                               fileOffset: nextOffset, index: index, header: header,
                               receivedBytes: nextReceived, pairing: pairing, on: connection,
                               saved: saved, resumeCapable: resumeCapable, binaryChunks: binaryChunks)
        }
    }

    private func decryptTransferChunk(_ data: Data, binaryChunks: Bool, pairing: Pairing) -> Data? {
        if binaryChunks {
            return RayClipCrypto.decryptCombinedData(data, keyBase64url: pairing.roomKey)
        }
        guard let encrypted = String(data: data, encoding: .utf8) else { return nil }
        return RayClipCrypto.decryptToData(encrypted, keyBase64url: pairing.roomKey)
    }

    private func sendFrame(_ payload: Data, on connection: NWConnection, completion: @escaping (Bool) -> Void) {
        guard payload.count <= Self.maxFrameSize else { completion(false); return }
        var length = UInt32(payload.count).bigEndian
        var frame = Data(bytes: &length, count: MemoryLayout<UInt32>.size)
        frame.append(payload)
        connection.send(content: frame, completion: .contentProcessed { error in
            completion(error == nil)
        })
    }

    private func receiveFrame(on connection: NWConnection, completion: @escaping (Data?) -> Void) {
        receiveExact(length: 4, on: connection) { lengthData in
            guard let lengthData, lengthData.count == 4 else { completion(nil); return }
            let length = lengthData.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            guard length > 0, length <= Self.maxFrameSize else { completion(nil); return }
            self.receiveExact(length: Int(length), on: connection, completion: completion)
        }
    }

    private func receiveExact(length: Int, on connection: NWConnection, completion: @escaping (Data?) -> Void) {
        var buffer = Data()
        func readMore() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: length - buffer.count) { data, _, complete, error in
                if let data { buffer.append(data) }
                if buffer.count >= length { completion(buffer); return }
                if error != nil || complete { completion(nil); return }
                readMore()
            }
        }
        readMore()
    }

    private func outputURL(for rawName: String, relativePath: String?) -> URL? {
        guard let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else { return nil }
        let dir = downloads.appendingPathComponent("Rayclip", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let pathComponents = (relativePath?.split(separator: "/").map(String.init) ?? [])
            .map(Self.sanitizedPathComponent)
            .filter { !$0.isEmpty }
        let cleanName = Self.sanitizedPathComponent(pathComponents.last ?? rawName)
            .nilIfEmpty ?? "Rayclip File"
        let subdirs = pathComponents.dropLast()
        let targetDir = subdirs.reduce(dir) { $0.appendingPathComponent($1, isDirectory: true) }
        try? FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)
        var candidate = targetDir.appendingPathComponent(cleanName)
        let ext = candidate.pathExtension
        let base = candidate.deletingPathExtension().lastPathComponent
        var i = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let name = ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)"
            candidate = dir.appendingPathComponent(name)
            i += 1
        }
        return candidate
    }

    private func partialsDirectoryURL() -> URL? {
        guard let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else { return nil }
        let dir = downloads
            .appendingPathComponent("Rayclip", isDirectory: true)
            .appendingPathComponent(Self.partialsFolder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func partialFileURL(for transferId: String) -> URL? {
        let clean = transferId
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .nilIfEmpty
        guard let clean, let dir = partialsDirectoryURL() else { return nil }
        return dir.appendingPathComponent("\(clean).part")
    }

    private func preparePartialFile(at url: URL, expectedSize: Int64) -> Int64? {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            guard fm.createFile(atPath: url.path, contents: nil) else { return nil }
            return 0
        }
        let currentSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        if currentSize < 0 || currentSize > expectedSize {
            try? fm.removeItem(at: url)
            guard fm.createFile(atPath: url.path, contents: nil) else { return nil }
            return 0
        }
        return currentSize
    }

    private static func sizeText(_ bytes: Int64) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        let kb = Double(bytes) / 1024
        if kb < 1024 { return String(format: "%.0f KB", kb) }
        let mb = kb / 1024
        if mb < 1024 { return String(format: "%.1f MB", mb) }
        return String(format: "%.2f GB", mb / 1024)
    }

    private static func badge(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "pdf": return "PDF"
        case "png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "tiff", "tif", "bmp": return "IMG"
        case "zip", "rar", "7z", "tar", "gz", "tgz", "bz2": return "ZIP"
        case "dmg", "pkg", "iso": return "DMG"
        case "txt", "md", "rtf", "log": return "TXT"
        case "doc", "docx", "pages": return "DOC"
        case "xls", "xlsx", "csv", "numbers": return "XLS"
        case "ppt", "pptx", "key": return "PPT"
        case "mp4", "mov", "avi", "mkv", "webm", "m4v": return "VID"
        case "mp3", "wav", "aac", "flac", "m4a", "ogg": return "AUD"
        case "app": return "APP"
        case "": return "FILE"
        default: return String(ext.uppercased().prefix(3))
        }
    }

    private static func sanitizedPathComponent(_ raw: String) -> String {
        raw.replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func mimeType(for url: URL) -> String {
        if let type = UTType(filenameExtension: url.pathExtension),
           let mime = type.preferredMIMEType {
            return mime
        }
        return "application/octet-stream"
    }

    private static func cachedPeerDefaultsKey(roomId: String) -> String {
        cachedPeerDefaultsPrefix + roomId
    }

    private func cachePeerEndpoint(_ endpoint: NWEndpoint, roomId: String) {
        guard case .hostPort(let host, let port) = endpoint else { return }
        let hostString = "\(host)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hostString.isEmpty else { return }
        peerEndpoint = endpoint
        UserDefaults.standard.set(
            ["host": hostString, "port": Int(port.rawValue)],
            forKey: Self.cachedPeerDefaultsKey(roomId: roomId)
        )
    }

    private func clearCachedPeerEndpoint(roomId: String) {
        UserDefaults.standard.removeObject(forKey: Self.cachedPeerDefaultsKey(roomId: roomId))
    }

    private func loadSavedPeerEndpoint(roomId: String) -> NWEndpoint? {
        guard let cached = UserDefaults.standard.dictionary(forKey: Self.cachedPeerDefaultsKey(roomId: roomId)),
              let host = cached["host"] as? String,
              let portValue = cached["port"] as? Int,
              (1...65535).contains(portValue),
              let port = NWEndpoint.Port(rawValue: UInt16(portValue)) else {
            return nil
        }
        let normalizedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedHost.isEmpty else { return nil }
        guard isHostOnCurrentLocalNetwork(normalizedHost) else {
            clearCachedPeerEndpoint(roomId: roomId)
            return nil
        }
        return .hostPort(host: NWEndpoint.Host(normalizedHost), port: port)
    }

    private func prioritizedHosts(_ hosts: [String]) -> [String] {
        var ordered: [String] = []
        var seen = Set<String>()
        if let knownHost = currentPeerHost(), seen.insert(knownHost).inserted {
            ordered.append(knownHost)
        }
        for raw in hosts {
            let host = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !host.isEmpty else { continue }
            if seen.insert(host).inserted {
                ordered.append(host)
            }
        }
        return ordered
    }

    private func currentPeerHost() -> String? {
        guard case .hostPort(let host, _) = peerEndpoint else { return nil }
        let value = "\(host)".trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private func isHostOnCurrentLocalNetwork(_ host: String) -> Bool {
        let parts = host.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return true } // non-IPv4 or hostname: keep it
        let prefix = "\(parts[0]).\(parts[1]).\(parts[2])."
        return Self.localIPv4Addresses().contains { $0.hasPrefix(prefix) }
    }

    private static func localSubnetCandidates() -> [String] {
        let own = Set(localIPv4Addresses())
        var candidates: [String] = []
        var seen = Set<String>()
        for ip in own {
            let parts = ip.split(separator: ".").compactMap { Int($0) }
            guard parts.count == 4 else { continue }
            let prefix = "\(parts[0]).\(parts[1]).\(parts[2])"
            for host in 1...254 {
                let candidate = "\(prefix).\(host)"
                if own.contains(candidate) || !seen.insert(candidate).inserted { continue }
                candidates.append(candidate)
            }
        }
        return candidates
    }

    private static func localIPv4Addresses() -> [String] {
        var result: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(ptr.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0,
                  let addr = ptr.pointee.ifa_addr,
                  addr.pointee.sa_family == UInt8(AF_INET) else { continue }

            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let len = socklen_t(addr.pointee.sa_len)
            if getnameinfo(addr, len, &hostname, socklen_t(hostname.count),
                           nil, 0, NI_NUMERICHOST) == 0 {
                result.append(String(cString: hostname))
            }
        }
        return result
    }
}

private struct LocalPayload {
    let name: String
    let mimeType: String
    let kind: String
    let bytes: Data
    let sentAtMs: Int64?
}

private struct TransferHeader: Codable {
    let protocolVersion: Int
    let roomId: String
    let sourceDeviceId: String
    let sourceDeviceName: String
    let fileCount: Int
    let totalBytes: Int64
    let auth: String
    let fileResume: Bool?
    let binaryChunks: Bool?
}

private struct TransferFileMetadata: Codable {
    let name: String
    let size: Int64
    let mimeType: String
    let kind: String?
    let transferId: String?
    let sentAtMs: Int64?
    let relativePath: String?

    init(name: String, size: Int64, mimeType: String, kind: String? = "file",
         transferId: String? = nil, sentAtMs: Int64? = nil, relativePath: String? = nil) {
        self.name = name
        self.size = size
        self.mimeType = mimeType
        self.kind = kind
        self.transferId = transferId
        self.sentAtMs = sentAtMs
        self.relativePath = relativePath
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
