import SwiftUI
import AppKit

/// Drives the Dynamic-Island-style notch. Persistent while paired: a compact
/// notch sits at the top center and **expands on click** (or when an event
/// arrives) into a two-screen panel (Home / Files) with a persistent top bar.
///
/// The hosting window stays a FIXED size; the notch *shape* animates its frame
/// inside it — smooth grow/shrink, and empty space outside the activation halo
/// passes clicks through.
final class NotchController: ObservableObject {
    static let shared = NotchController()
    static let compactPointerHorizontalSlop: CGFloat = 38
    static let hasCompletedFirstRunWelcomeKey = "hasCompletedFirstRunWelcome"
    private static let soundEnabledDefaultsKey = "rayclip.notch.sound.enabled"
    private static let batteryAlertsEnabledDefaultsKey = "rayclip.notch.battery80Alert.enabled"
    private static let batteryAlertPresentationDefaultsKey = "rayclip.notch.batteryAlert.presentation"
    private static let lowBatteryThresholds = [5, 10, 20]

    enum Tab: Int { case home, files, downloads }
    /// The Home screen shows the latest incoming item, whether text or screenshot.
    enum HomeContent: Int { case text, screenshot }
    struct Banner: Equatable { let symbol: String; let text: String }

    enum BatteryAlertPresentation: String, CaseIterable, Identifiable {
        case pill
        case notch

        var id: String { rawValue }

        var label: String {
            switch self {
            case .pill: return "Pill"
            case .notch: return "Notch Opening"
            }
        }
    }

    struct BatteryPill: Identifiable, Equatable {
        enum Tone: Equatable { case charging, low }

        let id: UUID
        let percent: Int
        let title: String
        let subtitle: String
        let tone: Tone

        init(percent: Int, title: String, subtitle: String, tone: Tone) {
            self.id = UUID()
            self.percent = max(0, min(100, percent))
            self.title = title
            self.subtitle = subtitle
            self.tone = tone
        }
    }

    @Published private(set) var hovering = false
    @Published private(set) var expanded = false
    @Published private(set) var tab: Tab = .home
    /// Direction of the last tab change, so the screens can slide the right way.
    @Published private(set) var slideForward = true

    @Published private(set) var latestHomeContent: HomeContent = .text

    // Top-bar state
    @Published var isPaired = false
    @Published var peerName = "your phone"
    @Published var phoneBattery: Int?
    @Published var phoneCharging = false
    @Published private(set) var batteryAlertsEnabled = NotchController.loadBatteryAlertsEnabled()
    @Published private(set) var batteryAlertPresentation = NotchController.loadBatteryAlertPresentation()
    @Published private(set) var batteryPill: BatteryPill?
    @Published private(set) var isOffline = false
    @Published private(set) var showFirstRunWelcome = false
    @Published private(set) var soundEnabled = NotchController.loadSoundEnabled()

    // Retained recent items (for Home / Files)
    @Published var thumbnail: NSImage?
    @Published private(set) var hasScreenshot = false
    @Published private(set) var screenshotDevice = ""
    @Published private(set) var lastClipText = ""
    @Published private(set) var lastClipDevice = ""
    /// Set when the latest clip is (or contains) a web link, so Home can offer
    /// an Open button. Computed once per clip — not on every layout pass.
    @Published private(set) var lastClipURL: URL?

    // Transient banner (demo steps, "Copied from…", "Sent")
    @Published private(set) var banner: Banner?

    @Published private(set) var compactSize = CGSize(width: 200, height: 32)

    private var pinned = false
    private var userOpened = false
    private var pinnedWork: DispatchWorkItem?
    private var bannerWork: DispatchWorkItem?
    private var batteryPillWork: DispatchWorkItem?
    private var window: NotchPanel?
    private var active = false
    private var alerted80ForCurrentCharge = false
    private var alerted100ForCurrentCharge = false
    private var alertedLowBatteryThresholds = Set<Int>()

    static let windowSize = CGSize(width: 680, height: 540)
    private static let incomingAutoCloseScale: TimeInterval = 0.65
    private static let incomingScreenshotPinSeconds: TimeInterval = 3.6 * incomingAutoCloseScale
    private static let incomingClipboardPinSeconds: TimeInterval = 2.4 * incomingAutoCloseScale
    private let incomingSound: NSSound? = NotchController.makeIncomingSound()

    /// The expanded notch grows *taller* on the Downloads screen only when the
    /// recent-Downloads preview is enabled; otherwise it matches Home/Files.
    var expandedSize: CGSize {
        switch tab {
        // Home grows for the screenshot sub-view (thumbnail + buttons); the text
        // sub-view matches the Files screen height for a consistent default.
        // Only Home shows the offline prompt — Downloads/Files are local and stay
        // available with no internet.
        case .home:
            if isOffline { return CGSize(width: 480, height: 190) }
            return CGSize(width: 480, height: 230)
        case .files: return CGSize(width: 480, height: 230)
        case .downloads:
            return DownloadsManager.shared.showLatestInNotch
                ? CGSize(width: 480, height: 408)
                : CGSize(width: 480, height: 230)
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
        batteryPillWork?.cancel(); batteryPill = nil
        thumbnail = nil; hasScreenshot = false
        userOpened = false
        hovering = false; expanded = false
        showFirstRunWelcome = false
        window?.orderOut(nil)
    }

    // MARK: - Events (main thread)

    func showScreenshot(thumbnail: NSImage?, deviceName: String) {
        self.thumbnail = thumbnail
        self.hasScreenshot = true
        self.screenshotDevice = deviceName
        latestHomeContent = .screenshot
        select(tab: .home)
        pin(seconds: Self.incomingScreenshotPinSeconds)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    func noteClip(text: String, deviceName: String) {
        lastClipText = text
        lastClipDevice = deviceName
        lastClipURL = Self.firstWebURL(in: text)
        latestHomeContent = .text
        select(tab: .home)
        pin(seconds: Self.incomingClipboardPinSeconds)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    /// Plays the receive sound for incoming clipboard/screenshot/file events.
    func playIncomingFeedback(force: Bool = false) {
        guard force || soundEnabled else { return }
        incomingSound?.stop()
        incomingSound?.play()
    }

    /// Toggle notch receive sounds. Re-enabling previews the sound immediately.
    func toggleSoundEnabled() {
        setSoundEnabled(!soundEnabled)
    }

    func setSoundEnabled(_ enabled: Bool) {
        guard soundEnabled != enabled else { return }
        soundEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.soundEnabledDefaultsKey)
        if enabled {
            playIncomingFeedback(force: true)
        }
    }

    func setBatteryAlertsEnabled(_ enabled: Bool) {
        batteryAlertsEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.batteryAlertsEnabledDefaultsKey)
        if !enabled {
            alerted80ForCurrentCharge = false
            alerted100ForCurrentCharge = false
            alertedLowBatteryThresholds.removeAll()
            hideBatteryPill()
        }
    }

    func setBatteryAlertPresentation(_ presentation: BatteryAlertPresentation) {
        guard batteryAlertPresentation != presentation else { return }
        batteryAlertPresentation = presentation
        UserDefaults.standard.set(presentation.rawValue, forKey: Self.batteryAlertPresentationDefaultsKey)
        if presentation == .notch {
            hideBatteryPill()
        }
    }

    func revealFiles(seconds: TimeInterval = 4) {
        activate()
        select(tab: .files)
        pin(seconds: seconds)
    }

    func collapseFilesAfterCompletedAnimationIfIdle() {
        let files = LocalFileTransferManager.shared
        guard tab == .files,
              !files.busy,
              files.pendingFiles.isEmpty,
              files.queuedFiles.isEmpty,
              files.progress == nil else { return }
        pinnedWork?.cancel()
        pinnedWork = nil
        pinned = false
        recompute()
    }

    /// Trackpad swipes move through the notch's screens as one carousel:
    /// Home text → Home screenshot → Files → Downloads.
    func swipeScreen(forward: Bool) {
        guard expanded else { return }
        if forward {
            switch tab {
            case .home:
                select(tab: .files)
            case .files:
                select(tab: .downloads)
            case .downloads:
                break
            }
        } else {
            switch tab {
            case .home:
                break
            case .files:
                select(tab: .home)
            case .downloads:
                select(tab: .files)
            }
        }
    }

    /// First-run welcome: open the notch so the unpaired Home screen (the
    /// "Welcome to Rayclip" + Get started action) is visible right away.
    func showFirstRunWelcomePrompt() {
        activate()
        showFirstRunWelcome = true
        select(tab: .home)
        pin(seconds: 10)
    }

    /// Backward-compatible alias used by older call sites.
    func playDemo() {
        showFirstRunWelcomePrompt()
    }

    /// Called by the notch's Get started button.
    func startPairingFromWelcome() {
        UserDefaults.standard.set(true, forKey: Self.hasCompletedFirstRunWelcomeKey)
        withAnimation(.notch) { showFirstRunWelcome = false }
        AppDelegate.shared?.showSettings(promptPairing: true)
    }

    /// Briefly reveals the notch on app launch so the user can see Rayclip is
    /// active after opening it from Finder/Spotlight.
    func revealOnLaunch(seconds: TimeInterval = 2.8) {
        activate()
        showFirstRunWelcome = false
        select(tab: .home)
        pin(seconds: seconds)
    }

    func clearScreenshot() {
        hasScreenshot = false
        thumbnail = nil
        if latestHomeContent == .screenshot, !lastClipText.isEmpty {
            latestHomeContent = .text
        }
        recompute()
    }

    func setPhoneBattery(percent: Int, charging: Bool) {
        guard isPaired else { return }
        let previous = phoneBattery
        let previousCharging = phoneBattery == nil ? nil : phoneCharging
        let clamped = max(0, min(100, percent))
        phoneBattery = clamped
        phoneCharging = charging
        handleBatteryThresholdAlerts(
            percent: clamped,
            previous: previous,
            previousCharging: previousCharging,
            charging: charging
        )
    }

    func clearPhoneBattery() {
        phoneBattery = nil
        phoneCharging = false
        alerted80ForCurrentCharge = false
        alerted100ForCurrentCharge = false
        alertedLowBatteryThresholds.removeAll()
        hideBatteryPill()
    }

    /// Reflect internet reachability. Going offline pops the notch with a
    /// "Please connect to internet" message (and hides the "Connected to…" line).
    func setOffline(_ offline: Bool) {
        guard isOffline != offline else { return }
        withAnimation(.notch) { isOffline = offline }
        if offline {
            activate()
            pin(seconds: 5)
        } else {
            recompute()
        }
    }

    /// Reflect pairing state in the notch (keeps the notch visible either way).
    func setPaired(_ paired: Bool, peerName: String?) {
        activate() // ensure the window exists even before first pairing
        isPaired = paired
        if let n = peerName?.nilIfEmpty { self.peerName = n }
        if paired { showFirstRunWelcome = false }
        if !paired {
            thumbnail = nil; hasScreenshot = false
            clearPhoneBattery()
            latestHomeContent = .text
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

    /// Send a Downloads file to the paired phone over the local Wi-Fi transfer path.
    func sendDownload(_ item: DownloadItem) {
        LocalFileTransferManager.shared.send(urls: [item.url])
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
        if !value {
            userOpened = false
            recompute()
        } else {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    func openFromUserClick() {
        activate()
        userOpened = true
        hovering = true
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        recompute()
    }

    func openSettings() {
        AppDelegate.shared?.showSettings()
    }

    func openPairingQRCode() {
        AppDelegate.shared?.showSettings(promptPairing: true)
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

    private func showBatteryPill(_ pill: BatteryPill, seconds: TimeInterval) {
        activate()
        withAnimation(.notch) { batteryPill = pill }
        batteryPillWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hideBatteryPill() }
        batteryPillWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func hideBatteryPill() {
        batteryPillWork?.cancel()
        batteryPillWork = nil
        withAnimation(.easeInOut(duration: 0.2)) { batteryPill = nil }
    }

    private func playBatteryAlertFeedback() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    private func handleBatteryThresholdAlerts(
        percent: Int,
        previous: Int?,
        previousCharging: Bool?,
        charging: Bool
    ) {
        guard batteryAlertsEnabled else { return }
        handleLowBatteryThresholdAlerts(percent: percent, charging: charging)

        if !charging || percent < 80 {
            alerted80ForCurrentCharge = false
        }
        if !charging || percent < 100 {
            alerted100ForCurrentCharge = false
        }

        guard charging, isPaired else { return }
        if previousCharging == false {
            showChargingStartedAlert(percent: percent)
            if percent >= 80 { alerted80ForCurrentCharge = true }
            if percent >= 100 { alerted100ForCurrentCharge = true }
            return
        }

        let crossed100 = percent >= 100 && (previous ?? 0) < 100
        let crossed80 = percent >= 80 && (previous ?? 0) < 80

        if crossed100, !alerted100ForCurrentCharge {
            alerted100ForCurrentCharge = true
            showBatteryChargeAlert(percent: 100)
        } else if crossed80, percent < 100, !alerted80ForCurrentCharge {
            alerted80ForCurrentCharge = true
            showBatteryChargeAlert(percent: 80)
        }
    }

    private func handleLowBatteryThresholdAlerts(percent: Int, charging: Bool) {
        for threshold in Self.lowBatteryThresholds where percent > threshold {
            alertedLowBatteryThresholds.remove(threshold)
        }

        guard isPaired, !charging else { return }
        guard let threshold = Self.lowBatteryThresholds.first(where: {
            percent <= $0 && !alertedLowBatteryThresholds.contains($0)
        }) else {
            return
        }

        for seenThreshold in Self.lowBatteryThresholds where seenThreshold >= threshold {
            alertedLowBatteryThresholds.insert(seenThreshold)
        }
        showLowBatteryAlert(percent: percent, threshold: threshold)
    }

    private func showBatteryChargeAlert(percent: Int) {
        activate()
        let deviceName = peerName.nilIfEmpty ?? "Your phone"
        let title: String
        if percent >= 100 {
            title = "Fully Charged"
        } else {
            title = "\(percent)% Charged"
        }
        presentBatteryAlert(
            BatteryPill(
                percent: percent,
                title: title,
                subtitle: deviceName,
                tone: .charging
            ),
            banner: Banner(symbol: percent >= 100 ? "battery.100" : "battery.75",
                           text: "\(deviceName) is \(percent)% charged"),
            seconds: 5
        )
    }

    private func showLowBatteryAlert(percent: Int, threshold: Int) {
        activate()
        let deviceName = peerName.nilIfEmpty ?? "Your phone"
        let seconds = lowBatteryAlertSeconds(for: threshold)
        presentBatteryAlert(
            BatteryPill(
                percent: percent,
                title: "Low Battery",
                subtitle: lowBatteryPillSubtitle(),
                tone: .low
            ),
            banner: Banner(symbol: lowBatteryAlertSymbol(for: threshold),
                           text: lowBatteryAlertText(percent: percent, threshold: threshold, deviceName: deviceName)),
            seconds: seconds
        )
    }

    private func showChargingStartedAlert(percent: Int) {
        activate()
        let deviceName = peerName.nilIfEmpty ?? "Your phone"
        presentBatteryAlert(
            BatteryPill(
                percent: percent,
                title: "Charging",
                subtitle: deviceName,
                tone: .charging
            ),
            banner: Banner(symbol: "bolt.fill", text: "\(deviceName) started charging"),
            seconds: 4.5
        )
    }

    private func presentBatteryAlert(_ pill: BatteryPill, banner: Banner, seconds: TimeInterval) {
        switch batteryAlertPresentation {
        case .pill:
            showBatteryPill(pill, seconds: seconds)
        case .notch:
            select(tab: .home)
            flashBanner(banner, seconds: seconds)
            pin(seconds: seconds)
        }
        playBatteryAlertFeedback()
    }

    private func lowBatteryAlertSymbol(for threshold: Int) -> String {
        switch threshold {
        case 20: return "battery.25"
        case 10: return "exclamationmark.triangle.fill"
        default: return "exclamationmark.octagon.fill"
        }
    }

    private func lowBatteryAlertText(percent: Int, threshold: Int, deviceName: String) -> String {
        "\(deviceName) battery is \(percent)%. Plug in soon to recharge."
    }

    private func lowBatteryPillSubtitle() -> String {
        "Plug in soon to recharge"
    }

    private func lowBatteryAlertSeconds(for threshold: Int) -> TimeInterval {
        switch threshold {
        case 20: return 5
        case 10: return 6
        default: return 8
        }
    }

    private func recompute() {
        let nowExpanded = userOpened || pinned
        if nowExpanded && !expanded && tab == .downloads {
            DownloadsManager.shared.refresh()
        }
        withAnimation(.notch) { expanded = nowExpanded }
    }

    private func ensureWindow() {
        if window != nil { return }
        let panel = NotchPanel(contentRect: NSRect(origin: .zero, size: Self.windowSize))
        panel.controller = self
        let hostingView = NotchDropHostingView(rootView: NotchView(controller: self))
        hostingView.controller = self
        panel.contentView = hostingView
        window = panel
    }

    private func position() {
        guard let window, let screen = NSScreen.main else { return }
        let s = Self.windowSize
        window.setFrame(NSRect(x: screen.frame.midX - s.width / 2,
                               y: screen.frame.maxY - s.height,
                               width: s.width, height: s.height), display: true)
    }

    /// The first http(s) link in `text`, if any. Uses the system link detector,
    /// so it catches "https://…", "www.…", and bare domains alike.
    static func firstWebURL(in text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 2048,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        else { return nil }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        for match in detector.matches(in: trimmed, options: [], range: range) {
            if let url = match.url, let scheme = url.scheme?.lowercased(),
               scheme == "http" || scheme == "https" {
                return url
            }
        }
        return nil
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

    private static func makeIncomingSound() -> NSSound? {
        if let url = Bundle.main.url(forResource: "dragon-studio-notification-click-sound-455421",
                                     withExtension: "mp3"),
           let sound = NSSound(contentsOf: url, byReference: true) {
            sound.volume = 0.9
            return sound
        }
        let candidates = ["Glass", "Ping", "Pop", "Tink", "Hero"]
        for name in candidates {
            if let sound = NSSound(named: NSSound.Name(name)) {
                sound.volume = 0.72
                return sound
            }
        }
        return nil
    }

    private static func loadSoundEnabled() -> Bool {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: soundEnabledDefaultsKey) != nil else { return true }
        return defaults.bool(forKey: soundEnabledDefaultsKey)
    }

    private static func loadBatteryAlertsEnabled() -> Bool {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: batteryAlertsEnabledDefaultsKey) != nil else { return true }
        return defaults.bool(forKey: batteryAlertsEnabledDefaultsKey)
    }

    private static func loadBatteryAlertPresentation() -> BatteryAlertPresentation {
        guard let raw = UserDefaults.standard.string(forKey: batteryAlertPresentationDefaultsKey),
              let presentation = BatteryAlertPresentation(rawValue: raw) else {
            return .pill
        }
        return presentation
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Borderless, non-activating, always-on-top panel hosting the notch.
final class NotchPanel: NSPanel {
    weak var controller: NotchController?

    private let swipeThreshold: CGFloat = 36
    private var swipeDeltaX: CGFloat = 0
    private var didHandleCurrentSwipe = false
    private var lastSwipeTime: TimeInterval = 0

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

    override func scrollWheel(with event: NSEvent) {
        guard isEventInsideNotch(event) else {
            super.scrollWheel(with: event)
            return
        }

        if event.phase.contains(.began) || event.momentumPhase.contains(.began) {
            resetSwipe()
        }

        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY
        let mostlyHorizontal = abs(dx) > abs(dy) * 1.25
        guard mostlyHorizontal else {
            super.scrollWheel(with: event)
            return
        }

        swipeDeltaX += dx
        if !didHandleCurrentSwipe && abs(swipeDeltaX) >= swipeThreshold {
            didHandleCurrentSwipe = true
            triggerSwipe(forward: swipeDeltaX < 0, timestamp: event.timestamp)
        }

        if event.phase.contains(.ended) || event.phase.contains(.cancelled) ||
            event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled) {
            resetSwipe()
        }
    }

    override func swipe(with event: NSEvent) {
        guard isEventInsideNotch(event), abs(event.deltaX) > abs(event.deltaY) else {
            super.swipe(with: event)
            return
        }
        triggerSwipe(forward: event.deltaX > 0, timestamp: event.timestamp)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown,
           isEventInsidePointerActivationZone(event),
           controller?.expanded == false {
            controller?.openFromUserClick()
            return
        }
        super.sendEvent(event)
    }

    private func resetSwipe() {
        swipeDeltaX = 0
        didHandleCurrentSwipe = false
    }

    private func triggerSwipe(forward: Bool, timestamp: TimeInterval) {
        guard timestamp - lastSwipeTime > 0.22 else { return }
        lastSwipeTime = timestamp
        controller?.swipeScreen(forward: forward)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    private func isEventInsideNotch(_ event: NSEvent) -> Bool {
        notchRect().contains(event.locationInWindow)
    }

    private func isEventInsidePointerActivationZone(_ event: NSEvent) -> Bool {
        pointerActivationRect().contains(event.locationInWindow)
    }

    private func notchRect() -> NSRect {
        guard let controller else { return .zero }
        let size = controller.expanded ? controller.expandedSize : controller.compactSize
        return NSRect(
            x: (frame.width - size.width) / 2,
            y: frame.height - size.height,
            width: size.width,
            height: size.height
        )
    }

    private func pointerActivationRect() -> NSRect {
        guard let controller else { return .zero }
        let size = controller.expanded ? controller.expandedSize : controller.compactSize
        let horizontalSlop = controller.expanded ? 0 : NotchController.compactPointerHorizontalSlop
        return NSRect(
            x: (frame.width - size.width) / 2 - horizontalSlop,
            y: frame.height - size.height,
            width: size.width + horizontalSlop * 2,
            height: size.height
        )
    }
}

final class NotchDropHostingView: NSHostingView<NotchView> {
    weak var controller: NotchController?

    private let fileDropHorizontalSlop: CGFloat = 42
    private let fileDropBottomSlop: CGFloat = 30
    private var fileDragTargeted = false

    required init(rootView: NotchView) {
        super.init(rootView: rootView)
        registerForDraggedTypes([.fileURL])
    }

    @MainActor required dynamic init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileDragOperation(for: sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileDragOperation(for: sender)
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        setFileDragTargeted(false)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        hasFileURLs(sender.draggingPasteboard) && isDragInsideFileDropZone(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { setFileDragTargeted(false) }
        guard isDragInsideFileDropZone(sender) else { return false }
        let urls = fileURLs(from: sender.draggingPasteboard)
        guard !urls.isEmpty else { return false }
        LocalFileTransferManager.shared.stage(urls: urls)
        return true
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {
        setFileDragTargeted(false)
    }

    private func fileDragOperation(for sender: NSDraggingInfo) -> NSDragOperation {
        guard hasFileURLs(sender.draggingPasteboard) else {
            setFileDragTargeted(false)
            return []
        }
        setFileDragTargeted(isDragInsideFileDropZone(sender))
        return .copy
    }

    private func isDragInsideFileDropZone(_ sender: NSDraggingInfo) -> Bool {
        contains(convert(sender.draggingLocation, from: nil), in: fileDropRect())
    }

    private func setFileDragTargeted(_ targeted: Bool) {
        guard fileDragTargeted != targeted else { return }
        fileDragTargeted = targeted
        LocalFileTransferManager.shared.setDropTargeted(targeted)
    }

    private func hasFileURLs(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.canReadObject(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        )
    }

    private func fileURLs(from pasteboard: NSPasteboard) -> [URL] {
        let objects = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) ?? []
        return objects.compactMap { object in
            if let url = object as? URL {
                return url.isFileURL ? url : nil
            }
            if let nsURL = object as? NSURL {
                let url = nsURL as URL
                return url.isFileURL ? url : nil
            }
            return nil
        }
    }

    private func fileDropRect() -> NSRect {
        notchRect(size: fileDropActivationSize())
            .insetBy(dx: -fileDropHorizontalSlop, dy: -fileDropBottomSlop)
            .intersection(bounds)
    }

    private func fileDropActivationSize() -> CGSize {
        guard let controller else { return .zero }
        let compact = controller.compactSize
        let expanded = controller.expandedSize
        return CGSize(
            width: max(compact.width, expanded.width),
            height: max(compact.height, expanded.height)
        )
    }

    private func notchRect(size: CGSize) -> NSRect {
        return NSRect(
            x: (bounds.width - size.width) / 2,
            y: isFlipped ? 0 : bounds.height - size.height,
            width: size.width,
            height: size.height
        )
    }

    private func contains(_ point: NSPoint, in rect: NSRect) -> Bool {
        point.x >= rect.minX && point.x <= rect.maxX &&
            point.y >= rect.minY && point.y <= rect.maxY
    }
}
