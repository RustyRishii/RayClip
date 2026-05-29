import SwiftUI
import AppKit

/// Drives the Dynamic-Island-style notch. Persistent while paired: a compact
/// notch sits at the top center and **expands on hover** (or when an event
/// arrives), à la boring.notch.
///
/// The hosting window stays a FIXED size; the notch *shape* animates its frame
/// inside it. That keeps the grow/shrink buttery (no window-resize jank), and
/// the empty area around the shape isn't hit-testable, so clicks pass straight
/// through to the apps behind when the notch is collapsed.
final class NotchController: ObservableObject {
    static let shared = NotchController()

    enum Content: Equatable {
        case idle
        case screenshot(deviceName: String)
        case message(symbol: String, text: String)
        case demo(step: Int)
    }

    @Published private(set) var hovering = false
    @Published private(set) var expanded = false
    @Published private(set) var content: Content = .idle
    @Published var thumbnail: NSImage?
    @Published private(set) var compactSize = CGSize(width: 200, height: 32)

    // Phone battery (from the paired device's status pings).
    @Published var phoneBattery: Int?
    @Published var phoneCharging = false

    private var lastScreenshotDevice: String?
    private var pinned: Content?
    private var pinnedWork: DispatchWorkItem?
    private var window: NotchPanel?
    private var active = false

    /// Fixed window size — must be ≥ the largest expanded shape.
    static let windowSize = CGSize(width: 420, height: 180)
    static let expandedShapeSize = CGSize(width: 380, height: 150)

    // MARK: - Lifecycle

    func activate() {
        guard !active else { return }
        active = true
        measureNotch()
        ensureWindow()
        position()
        window?.orderFrontRegardless()
    }

    func deactivate() {
        active = false
        pinnedWork?.cancel(); pinned = nil
        thumbnail = nil; lastScreenshotDevice = nil
        hovering = false; expanded = false
        window?.orderOut(nil)
    }

    // MARK: - Events (main thread)

    func showScreenshot(thumbnail: NSImage?, deviceName: String) {
        self.thumbnail = thumbnail
        self.lastScreenshotDevice = deviceName
        pin(.screenshot(deviceName: deviceName), seconds: 6)
    }

    func showMessage(symbol: String, text: String) {
        pin(.message(symbol: symbol, text: text), seconds: 2.5)
    }

    func playDemo() {
        activate()
        pin(.demo(step: 0), seconds: 8)
        stepDemo(1, after: 2.4)
        stepDemo(2, after: 4.8)
    }

    /// User copied/downloaded the screenshot — stop offering it on hover.
    func clearScreenshot() {
        thumbnail = nil
        lastScreenshotDevice = nil
        if case .screenshot = pinned { pinnedWork?.cancel(); pinned = nil }
        recompute()
    }

    func setHovering(_ value: Bool) {
        guard hovering != value else { return }
        hovering = value
        if value {
            // Trackpad haptic on hover-enter, like boring.notch.
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        recompute()
    }

    func setPhoneBattery(percent: Int, charging: Bool) {
        phoneBattery = percent
        phoneCharging = charging
    }

    // MARK: - Internals

    private func pin(_ c: Content, seconds: TimeInterval) {
        activate()
        pinnedWork?.cancel()
        pinned = c
        recompute()
        let work = DispatchWorkItem { [weak self] in
            self?.pinned = nil
            self?.recompute()
        }
        pinnedWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func stepDemo(_ step: Int, after: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + after) { [weak self] in
            guard let self, case .demo = self.pinned else { return }
            self.pinned = .demo(step: step)
            self.recompute()
        }
    }

    private func recompute() {
        let newContent: Content
        let shouldExpand: Bool
        if let pinned {
            newContent = pinned; shouldExpand = true
        } else if hovering {
            newContent = lastScreenshotDevice.map { .screenshot(deviceName: $0) } ?? .idle
            shouldExpand = true
        } else {
            newContent = .idle; shouldExpand = false
        }
        withAnimation(.notch) {
            content = newContent
            expanded = shouldExpand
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
        let x = screen.frame.midX - s.width / 2
        let y = screen.frame.maxY - s.height
        window.setFrame(NSRect(x: x, y: y, width: s.width, height: s.height), display: true)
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
