import SwiftUI

@main
struct RayClipMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var syncManager = SyncManager.shared
    @AppStorage("isMenuBarIconVisible") var isMenuBarIconVisible = true

    init() {
        // The menu bar icon is the app's only UI (it's an LSUIElement app — no
        // Dock, no window by default). "Hide Menu Bar Icon" / "Run in Background"
        // is therefore session-only: always restore the icon on launch so the
        // app can never start up invisible with no way to reach it.
        UserDefaults.standard.set(true, forKey: "isMenuBarIconVisible")
    }

    var body: some Scene {
        MenuBarExtra("Rayclip", systemImage: syncManager.isPaired ? "paperclip" : "paperclip.badge.ellipsis", isInserted: $isMenuBarIconVisible) {
            MenuBarPanelView(syncManager: syncManager, isMenuBarIconVisible: $isMenuBarIconVisible)
        }
        .menuBarExtraStyle(.window)
    }
}
