import UIKit
import UserNotifications

/// Lets the walk timer chime show while LOKI is open on screen, with a light tap.
/// Every other LOKI notification behaves exactly as before (hidden while the app is open).
final class ChimeNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ChimeNotifier()

    func activate() {
        UNUserNotificationCenter.current().delegate = self
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        guard notification.request.identifier.hasPrefix("chime.") else {
            completionHandler([])
            return
        }
        let settings = ChimeSettings.load()
        if settings.vibrate {
            DispatchQueue.main.async { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        }
        completionHandler(settings.sound ? [.banner, .sound] : [.banner])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}
