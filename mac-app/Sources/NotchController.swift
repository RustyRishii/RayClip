import SwiftUI
import AppKit

/// Drives the Dynamic-Island-style notch. Persistent while paired: a compact
/// notch sits at the top center and **expands on hover** (or when an event
/// arrives) into a two-screen panel (Home / Files) with a persistent top bar.
///
/// The hosting window stays a FIXED size; the notch *shape* animates its frame
/// inside it — smooth grow/shrink, and the empty area passes clicks through.
final class NotchController: ObservableObject {
    static let shared = NotchController()

    enum Tab: Int { case home, files, downloads }
    /// The Home screen's two sub-views: latest copied text, latest screenshot.
    enum HomeTab: Int { case text, screenshot }
    struct Banner: Equatable { let symbol: String; let text: String }

    @Published private(set) var hovering = false
    @Published private(set) var expanded = false
    @Published private(set) var tab: Tab = .home
    /// Direction of the last tab change, so the screens can slide the right way.
    @Published private(set) var slideForward = true

    @Published private(set) var homeTab: HomeTab = .text
    @Published private(set) var homeSlideForward = true

    // Top-bar state
    @Published var isPaired = false
    @Published var peerName = "your phone"
    @Published var phoneBattery: Int?
    @Published var phoneCharging = false
    @Published private(set) var isOffline = false
    /// Whether the paired peer currently has a live connection to the relay.
    @Published private(set) var peerOnline = true

    // Retained recent items (for Home / Files)
    @Published var thumbnail: NSImage?
    @Published private(set) var hasScreenshot = false
    @Published private(set) var screenshotDevice = ""
    @Published private(set) var lastClipText = ""
    @Published private(set) var lastClipDevice = ""

    // Transient banner (demo steps, "Copied from…", "Sent")
    @Published private(set) var banner: Banner?

    @Published private(set) var compactSize = CGSize(width: 200, height: 32)

    private var pinned = false
    private var pinnedWork: DispatchWorkItem?
    private var bannerWork: DispatchWorkItem?
    private var peerOfflineWork: DispatchWorkItem?
    private var window: NotchPanel?
    private var active = false

    static let windowSize = CGSize(width: 560, height: 540)

    /// The expanded notch grows *taller* on the Downloads screen to fit the
    /// list — but keeps the same width as Home so the top bar doesn't shift.
    var expandedSize: CGSize {
        switch tab {
        // Home grows for the screenshot sub-view (thumbnail + buttons); the text
        // sub-view matches the Files screen height for a consistent default.
        // Only Home shows the offline prompt — Downloads/Files are local and stay
        // available with no internet.
        case .home:
            if isOffline { return CGSize(width: 480, height: 190) }
            return CGSize(width: 480, height: homeTab == .screenshot ? 285 : 230)
        case .files: return CGSize(width: 480, height: 230)
        case .downloads: return CGSize(width: 480, height: 440)
        }
    }

    // MARK: - Lifecycle

    func activate() {
        isPaired = PairStore.load() != nil
        peerName = PairStore.load()?.peerDeviceName.nilIfEmpty ?? "your phone"
        guard !active else { return }
        active = true
        measureNotch()
        ensureWindow()
        position()
        window?.orderFrontRegardless()
    }

    func deactivate() {
        active = false
        pinnedWork?.cancel(); pinned = false
        bannerWork?.cancel(); banner = nil
        thumbnail = nil; hasScreenshot = false
        hovering = false; expanded = false
        window?.orderOut(nil)
    }

    // MARK: - Events (main thread)

    func showScreenshot(thumbnail: NSImage?, deviceName: String) {
        self.thumbnail = thumbnail
        self.hasScreenshot = true
        self.screenshotDevice = deviceName
        select(tab: .home)
        selectHome(.screenshot) // pop to the screenshot sub-view
        pin(seconds: 4.5)
    }

    func noteClip(text: String, deviceName: String) {
        lastClipText = text
        lastClipDevice = deviceName
        select(tab: .home)
        selectHome(.text) // pop to the text sub-view (the latest clip lives here now)
        pin(seconds: 3)
    }

    /// Switch the Home sub-view (text ↔ screenshot), remembering slide direction.
    func selectHome(_ newTab: HomeTab) {
        guard newTab != homeTab else { return }
        homeSlideForward = newTab.rawValue > homeTab.rawValue
        homeTab = newTab
    }

    /// First-run welcome: open the notch so the unpaired Home screen (the
    /// "RayClip" title + tagline + Pair button) is visible right away.
    func playDemo() {
        activate()
        select(tab: .home)
        pin(seconds: 8)
    }

    func clearScreenshot() {
        hasScreenshot = false
        thumbnail = nil
        // After acting on the screenshot, fall back to the text sub-view if there
        // is one, so we don't sit on an empty "no screenshot" panel.
        if !lastClipText.isEmpty { selectHome(.text) }
        recompute()
    }

    func setPhoneBattery(percent: Int, charging: Bool) {
        phoneBattery = percent
        phoneCharging = charging
    }

    /// Reflect the peer's live connection. When it drops, the top line switches
    /// to "{Device} disconnected" and the notch pops to announce it; pairing is
    /// untouched and it reconnects on its own. The "offline" edge is debounced so
    /// a brief reconnect on the peer doesn't flap the status.
    func setPeerOnline(_ online: Bool) {
        guard isPaired else { peerOnline = online; return }
        peerOfflineWork?.cancel()
        if online {
            applyPeerOnline(true)
        } else {
            let work = DispatchWorkItem { [weak self] in self?.applyPeerOnline(false) }
            peerOfflineWork = work
            // Only pop "disconnected" for a *sustained* absence. A real internet
            // loss persists; transient gaps — a server cold-start, an SSE
            // reconnect race, or one late heartbeat while the phone briefly
            // dozes — clear well within this window (a follow-up presence cancels
            // it), so the notch never pops a false alarm.
            DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: work)
        }
    }

    private func applyPeerOnline(_ online: Bool) {
        guard peerOnline != online else { return }
        peerOnline = online
        activate()
        select(tab: .home)
        let banner = online
            ? Banner(symbol: "checkmark.circle.fill", text: "\(peerName) reconnected")
            : Banner(symbol: "wifi.slash", text: "\(peerName) disconnected — check internet on both devices")
        flashBanner(banner, seconds: online ? 3 : 4)
        pin(seconds: online ? 3 : 4)
    }

    /// Reflect internet reachability. Going offline pops the notch with a
    /// "Please connect to internet" message (and hides the "Connected to…" line).
    func setOffline(_ offline: Bool) {
        guard isOffline != offline else { return }
        withAnimation(.notch) { isOffline = offline }
        if offline {
            activate()
            pin(seconds: 5) // announce, then it stays available on hover
        } else {
            recompute()
        }
    }

    /// Reflect pairing state in the notch (keeps the notch visible either way).
    func setPaired(_ paired: Bool, peerName: String?) {
        activate() // ensure the window exists even before first pairing
        isPaired = paired
        if let n = peerName?.nilIfEmpty { self.peerName = n }
        peerOfflineWork?.cancel()
        peerOnline = true // re-assessed by the next presence event
        if !paired {
            thumbnail = nil; hasScreenshot = false; phoneBattery = nil
            homeTab = .text
        }
    }

    /// Switch screens, remembering the direction so the slide animates correctly.
    func select(tab newTab: Tab) {
        guard newTab != tab else {
            if newTab == .downloads { DownloadsManager.shared.refresh() }
            return
        }
        slideForward = newTab.rawValue > tab.rawValue
        tab = newTab
        if newTab == .downloads { DownloadsManager.shared.refresh() }
    }

    /// Send a Downloads file to the paired phone. (Transfer is not wired yet —
    /// the UI ships first; the send path lands with file sharing.)
    func sendDownload(_ item: DownloadItem) {
        // TODO: encrypt + relay the file to Android.
    }

    /// Pop the notch with a pairing confirmation ("Paired with…" / "Device
    /// unpaired"). Shown on the Home screen as a transient banner.
    func flashPairing(_ text: String, symbol: String) {
        activate()
        select(tab: .home)
        flashBanner(Banner(symbol: symbol, text: text), seconds: 4)
        pin(seconds: 4)
    }

    func setHovering(_ value: Bool) {
        guard hovering != value else { return }
        hovering = value
        if value {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        recompute()
    }

    func openSettings() {
        AppDelegate.shared?.showSettings()
    }

    // MARK: - Internals

    private func pin(seconds: TimeInterval) {
        activate()
        pinned = true
        recompute()
        pinnedWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.pinned = false; self?.recompute() }
        pinnedWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func flashBanner(_ b: Banner, seconds: TimeInterval) {
        withAnimation(.notch) { banner = b }
        bannerWork?.cancel()
        let work = DispatchWorkItem { [weak self] in withAnimation(.notch) { self?.banner = nil } }
        bannerWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func recompute() {
        let nowExpanded = hovering || pinned
        if nowExpanded && !expanded && tab == .downloads {
            DownloadsManager.shared.refresh()
        }
        withAnimation(.notch) { expanded = nowExpanded }
    }

    private func ensureWindow() {
        if window != nil { return }
        let panel = NotchPanel(contentRect: NSRect(origin: .zero, size: Self.windowSize))
        panel.contentView = NSHostingView(rootView: NotchView(controller: self))
        window = panel
    }

    private func position() {
        guard let window, let screen = NSScreen.main else { return }
        let s = Self.windowSize
        window.setFrame(NSRect(x: screen.frame.midX - s.width / 2,
                               y: screen.frame.maxY - s.height,
                               width: s.width, height: s.height), display: true)
    }

    private func measureNotch() {
        guard let screen = NSScreen.main else { return }
        let topInset = screen.safeAreaInsets.top
        if topInset > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            let notchWidth = screen.frame.width - left.width - right.width
            compactSize = CGSize(width: max(notchWidth, 180), height: max(topInset, 32))
        } else {
            compactSize = CGSize(width: 200, height: 32)
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Borderless, non-activating, always-on-top panel hosting the notch.
final class NotchPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: Int(NSWindow.Level.mainMenu.rawValue) + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
