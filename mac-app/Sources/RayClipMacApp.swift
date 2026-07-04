import SwiftUI

@main
struct RayClipMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // The menu bar icon is the app's primary UI. Always restore it on launch
        // so the app can never start up invisible with no way to reach it.
        UserDefaults.standard.set(true, forKey: "isMenuBarIconVisible")
    }

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
