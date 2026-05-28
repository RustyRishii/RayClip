import Foundation
import UserNotifications

/// macOS notifications for incoming screenshots.
///
/// When an image arrives (Android → Mac), we post a device-aware notification
/// with a "Copy" action. Clicking the banner *or* the Copy button fetches the
/// image on demand and writes it to the pasteboard — so the user never has to
/// open the menu bar (though they still can).
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private let center = UNUserNotificationCenter.current()
    private let categoryId = "rayclip.screenshot"
    private let copyActionId = "rayclip.copy"

    /// Call once at launch: set the delegate and register the Copy action.
    func configure() {
        center.delegate = self
        let copy = UNNotificationAction(
            identifier: copyActionId,
            title: "Copy",
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: categoryId,
            actions: [copy],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func requestAuthorization(_ completion: ((Bool) -> Void)? = nil) {
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { completion?(granted) }
        }
    }

    func authorizationStatus(_ completion: @escaping (UNAuthorizationStatus) -> Void) {
        center.getNotificationSettings { settings in
            DispatchQueue.main.async { completion(settings.authorizationStatus) }
        }
    }

    func showScreenshotReceived(deviceName: String) {
        let content = UNMutableNotificationContent()
        content.title = "Screenshot from \(deviceName)"
        content.body = "Click to copy, or open RayClip in the menu bar."
        content.categoryIdentifier = categoryId
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil
        )
        center.add(request, withCompletionHandler: nil)
    }

    // Show the banner even though we're a background (LSUIElement) app.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    // Clicking the banner or the Copy action both copy the pending image.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == copyActionId
            || response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            DispatchQueue.main.async { SyncManager.shared.fetchPendingImage() }
        }
        completionHandler()
    }
}
