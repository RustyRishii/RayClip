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

    enum Tab { case home, files }
    struct Banner: Equatable { let symbol: String; let text: String }

    @Published private(set) var hovering = false
    @Published private(set) var expanded = false
    @Published var tab: Tab = .home

    // Top-bar state
    @Published var peerName = "your phone"
    @Published var phoneBattery: Int?
    @Published var phoneCharging = false

    // Retained recent items (for Home / Files)
    @Published var thumbnail: NSImage?
    @Published private(set) var hasScreenshot = false
    @Published private(set) var screenshotDevice = ""
    @Published private(set) var lastClipText = ""
    @Published private(set) var lastClipDevice = ""

    // Transient banner (demo steps, "Copied from…", "Sent")
    @Published private(set) var banner: Banner?

    @Published private(set) var compactSize = CGSize(width: 200, height: 32)

    // Content fades in only AFTER the notch has finished expanding.
    @Published private(set) var contentReady = false

    private var pinned = false
    private var pinnedWork: DispatchWorkItem?
    private var bannerWork: DispatchWorkItem?
    private var contentWork: DispatchWorkItem?
    private var window: NotchPanel?
    private var active = false

    static let windowSize = CGSize(width: 520, height: 250)
    static let expandedShapeSize = CGSize(width: 480, height: 210)

    // MARK: - Lifecycle

    func activate() {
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
        contentWork?.cancel(); contentReady = false
        thumbnail = nil; hasScreenshot = false
        hovering = false; expanded = false
        window?.orderOut(nil)
    }

    // MARK: - Events (main thread)

    func showScreenshot(thumbnail: NSImage?, deviceName: String) {
        self.thumbnail = thumbnail
        self.hasScreenshot = true
        self.screenshotDevice = deviceName
        tab = .home
        pin(seconds: 6)
    }

    func noteClip(text: String, deviceName: String) {
        lastClipText = text
        lastClipDevice = deviceName
        flashBanner(Banner(symbol: "doc.on.doc.fill", text: "Copied from \(deviceName)"), seconds: 2.5)
        pin(seconds: 2.5)
    }

    func playDemo() {
        activate()
        flashBanner(Banner(symbol: "paperclip", text: "RayClip keeps your clipboard in sync"), seconds: 8)
        pin(seconds: 8)
        demoStep("doc.on.doc", "Copy on your phone — it lands here", after: 2.6)
        demoStep("photo", "Screenshots drop in right here. Hover anytime.", after: 5.0)
    }

    func clearScreenshot() {
        hasScreenshot = false
        thumbnail = nil
        recompute()
    }

    func setPhoneBattery(percent: Int, charging: Bool) {
        phoneBattery = percent
        phoneCharging = charging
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

    private func demoStep(_ symbol: String, _ text: String, after: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + after) { [weak self] in
            guard let self, self.pinned else { return }
            self.flashBanner(Banner(symbol: symbol, text: text), seconds: 3)
        }
    }

    private func recompute() {
        let shouldExpand = hovering || pinned
        withAnimation(.notch) { expanded = shouldExpand }

        // Render the inner content only once the notch has opened (and hide it
        // immediately on collapse, before the shape shrinks).
        contentWork?.cancel()
        if shouldExpand {
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.expanded else { return }
                withAnimation(.easeOut(duration: 0.18)) { self.contentReady = true }
            }
            contentWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.40, execute: work)
        } else {
            contentReady = false
        }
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
