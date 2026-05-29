import SwiftUI
import AppKit

/// Drives the Dynamic-Island-style notch panel. SyncManager calls into the
/// shared instance to present events; the controller owns the floating window
/// and an auto-dismiss timer.
final class NotchController: ObservableObject {
    static let shared = NotchController()

    enum Content: Equatable {
        case hidden
        case screenshot(deviceName: String)         // thumbnail held separately
        case message(symbol: String, text: String)  // brief status (copied / sent)
        case demo(step: Int)
    }

    @Published var content: Content = .hidden
    @Published var thumbnail: NSImage?
    @Published var expanded = false

    private var window: NotchWindow?
    private var dismissWorkItem: DispatchWorkItem?

    // Expanded panel size (the window is sized to this; the shape animates inside).
    static let panelWidth: CGFloat = 380
    static let panelHeight: CGFloat = 124

    // MARK: - Public API (call on main thread)

    func showScreenshot(thumbnail: NSImage?, deviceName: String) {
        self.thumbnail = thumbnail
        present(.screenshot(deviceName: deviceName), autoDismiss: 8)
    }

    func showMessage(symbol: String, text: String) {
        thumbnail = nil
        present(.message(symbol: symbol, text: text), autoDismiss: 2.5)
    }

    /// Self-playing first-run walkthrough.
    func playDemo() {
        thumbnail = nil
        present(.demo(step: 0), autoDismiss: nil)
        stepDemo(1, after: 2.2)
        stepDemo(2, after: 4.6)
        // Auto-dismiss after the last step lingers.
        let done = DispatchWorkItem { [weak self] in self?.dismiss() }
        dismissWorkItem = done
        DispatchQueue.main.asyncAfter(deadline: .now() + 7.5, execute: done)
    }

    private func stepDemo(_ step: Int, after: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + after) { [weak self] in
            guard let self, case .demo = self.content else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                self.content = .demo(step: step)
            }
        }
    }

    func dismiss() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            expanded = false
        }
        // Tear the window down after the collapse animation.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self, !self.expanded else { return }
            self.content = .hidden
            self.window?.orderOut(nil)
        }
    }

    // MARK: - Internals

    private func present(_ content: Content, autoDismiss: TimeInterval?) {
        ensureWindow()
        positionWindow()
        self.content = content
        window?.orderFrontRegardless()
        withAnimation(.spring(response: 0.45, dampingFraction: 0.78)) {
            expanded = true
        }
        dismissWorkItem?.cancel()
        if let secs = autoDismiss {
            let work = DispatchWorkItem { [weak self] in self?.dismiss() }
            dismissWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + secs, execute: work)
        }
    }

    private func ensureWindow() {
        if window != nil { return }
        let w = NotchWindow(
            contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: Self.panelHeight)
        )
        w.contentView = NSHostingView(rootView: NotchView(controller: self))
        window = w
    }

    private func positionWindow() {
        guard let window, let screen = NSScreen.main else { return }
        let f = screen.frame
        let x = f.midX - Self.panelWidth / 2
        let y = f.maxY - Self.panelHeight // flush to the top edge
        window.setFrame(NSRect(x: x, y: y, width: Self.panelWidth, height: Self.panelHeight),
                        display: true)
    }
}

/// Borderless, transparent, always-on-top window that hosts the notch panel.
final class NotchWindow: NSWindow {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect, styleMask: [.borderless],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        isMovableByWindowBackground = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    // Must become key so the Copy/Download buttons receive clicks.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
