import SwiftUI
import AppKit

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

    override init() {
        super.init()
        AppDelegate.shared = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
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
        // knows RayClip is active.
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
    /// user searches "RayClip" in Spotlight or Raycast and hits return. Since
    /// the sync agent is normally always running, this is the usual path.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func showSettings(promptPairing: Bool = false) {
        let rootView = SettingsView(syncManager: SyncManager.shared, forcePairPrompt: promptPairing)
        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: rootView)
            let window = NSWindow(contentViewController: hosting)
            window.title = "RayClip Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        } else {
            settingsWindow?.contentViewController = NSHostingController(rootView: rootView)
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
}
