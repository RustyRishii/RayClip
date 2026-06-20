import SwiftUI

@main
struct RayClipMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // The menu bar icon is the app's only UI (it's an LSUIElement app — no
        // Dock, no window by default). "Hide Menu Bar Icon" / "Run in Background"
        // is therefore session-only: always restore the icon on launch so the
        // app can never start up invisible with no way to reach it.
        UserDefaults.standard.set(true, forKey: "isMenuBarIconVisible")
    }

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
