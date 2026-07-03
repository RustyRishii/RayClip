import SwiftUI
import AppKit
import Combine

/// Owns the app lifecycle and the Settings window.
///
/// The Settings window is hosted directly via AppKit instead of the SwiftUI
/// `Settings` scene: an `LSUIElement` menu-bar app can't reliably pull a
/// SwiftUI-scene window to the front, and we need to open this window from two
/// places — the menu bar panel, and a Spotlight/Raycast re-launch of the app.
class AppDelegate: NSObject, NSApplicationDelegate {
    /// Direct reference so the menu bar panel can reach the delegate without
    /// depending on an `NSApp.delegate` cast.
    static private(set) var shared: AppDelegate?

    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var statusPopover: NSPopover?
    private var cancellables = Set<AnyCancellable>()
    private var allowImmediateTerminate = false
    private var showingQuitPrompt = false

    override init() {
        super.init()
        AppDelegate.shared = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.set(true, forKey: "isMenuBarIconVisible")
        setMenuBarIconVisible(true)
        SyncManager.shared.$isPaired
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateStatusItemIcon() }
            .store(in: &cancellables)

        // Register the notification category + delegate (the Copy action on the
        // "screenshot received" banner). Authorization is requested during
        // onboarding, not here, so we don't prompt before the user has paired.
        // Always show the notch, paired or not (unpaired shows a Pair button).
        NotchController.shared.activate()

        let firstRunWelcomeDone = UserDefaults.standard.bool(forKey: NotchController.hasCompletedFirstRunWelcomeKey)
        if !firstRunWelcomeDone && !SyncManager.shared.isPaired {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                NotchController.shared.showFirstRunWelcomePrompt()
            }
            return
        }

        // Every fresh app launch should briefly reveal the notch so the user
        // knows Rayclip is active.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            NotchController.shared.revealOnLaunch()
        }

        // First-run onboarding: if the app isn't configured yet, show Settings
        // so there's something to interact with. A configured app launches
        // quietly straight into the menu bar.
        if !SyncManager.shared.isPaired {
            showSettings()
        }
    }

    /// Called when the app is "opened" again while already running — e.g. the
    /// user searches "Rayclip" in Spotlight or Raycast and hits return. Since
    /// the sync agent is normally always running, this is the usual path.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    /// Intercepts all quit paths (menu bar button, Cmd+Q from notch, etc.) so
    /// the user always gets the same "Run in Background" choice.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if allowImmediateTerminate { return .terminateNow }
        if showingQuitPrompt { return .terminateCancel }

        showingQuitPrompt = true
        let decision = presentQuitPrompt()
        showingQuitPrompt = false

        switch decision {
        case .quit:
            allowImmediateTerminate = true
            return .terminateNow
        case .runInBackground:
            setMenuBarIconVisible(false)
            return .terminateCancel
        case .cancel:
            return .terminateCancel
        }
    }

    func setMenuBarIconVisible(_ visible: Bool) {
        UserDefaults.standard.set(visible, forKey: "isMenuBarIconVisible")
        if visible {
            createStatusItemIfNeeded()
        } else {
            statusPopover?.performClose(nil)
            statusPopover = nil
            if let statusItem {
                NSStatusBar.system.removeStatusItem(statusItem)
            }
            statusItem = nil
        }
    }

    private func createStatusItemIfNeeded() {
        guard statusItem == nil else {
            updateStatusItemIcon()
            return
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        item.button?.target = self
        item.button?.action = #selector(toggleStatusPopover(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateStatusItemIcon()
    }

    private func updateStatusItemIcon() {
        guard let button = statusItem?.button else { return }
        let symbol = SyncManager.shared.isPaired ? "paperclip" : "paperclip.badge.ellipsis"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Rayclip")
            ?? NSImage(systemSymbolName: "paperclip", accessibilityDescription: "Rayclip")
        image?.isTemplate = true
        button.image = image
        button.imagePosition = .imageOnly
        button.toolTip = SyncManager.shared.isPaired ? "Rayclip synced" : "Rayclip not paired"
    }

    @objc private func toggleStatusPopover(_ sender: Any?) {
        guard let button = statusItem?.button else { return }
        if statusPopover?.isShown == true {
            statusPopover?.performClose(sender)
            return
        }

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentSize = CGSize(width: 280, height: 260)
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPanelView(
                syncManager: SyncManager.shared,
                isMenuBarIconVisible: Binding(
                    get: { UserDefaults.standard.bool(forKey: "isMenuBarIconVisible") },
                    set: { [weak self] visible in self?.setMenuBarIconVisible(visible) }
                )
            )
        )
        statusPopover = popover
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showSettings(promptPairing: Bool = false) {
        let rootView = SettingsView(syncManager: SyncManager.shared, forcePairPrompt: promptPairing)
        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: rootView)
            let window = NSWindow(contentViewController: hosting)
            window.title = "Rayclip Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.contentMinSize = SettingsView.preferredWindowSize
            window.isReleasedWhenClosed = false
            window.setContentSize(SettingsView.preferredWindowSize)
            window.center()
            settingsWindow = window
        } else {
            settingsWindow?.contentViewController = NSHostingController(rootView: rootView)
            settingsWindow?.setContentSize(SettingsView.preferredWindowSize)
        }

        // An accessory (menu-bar) app needs this exact sequence to pull a window
        // reliably to the front.
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        settingsWindow?.orderFrontRegardless()
    }

    private enum QuitDecision {
        case quit
        case runInBackground
        case cancel
    }

    private func presentQuitPrompt() -> QuitDecision {
        let alert = NSAlert()
        alert.messageText = "Stop Clipboard Sync?"
        alert.informativeText = "If you quit Rayclip, your clipboard will no longer sync across your devices.\n\nIf you want to keep syncing but just want to hide the paperclip icon from your menu bar, choose 'Run in Background'."
        alert.addButton(withTitle: "Quit App")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Run in Background")

        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }

        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn:
            return .quit
        case .alertThirdButtonReturn:
            return .runInBackground
        default:
            return .cancel
        }
    }
}
