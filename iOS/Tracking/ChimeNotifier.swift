import UIKit
import UserNotifications

/// Lets the activity timer chime show while LOKI is open on screen, with a light tap, and handles the
/// quick-answer buttons on mood and after-walk notifications.
/// Every other LOKI notification behaves exactly as before (hidden while the app is open).
final class ChimeNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ChimeNotifier()

    func activate() {
        UNUserNotificationCenter.current().delegate = self
        Reminders.registerCategories()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // Rain and storm heads ups, and "out for a walk" notices, show and ring even with LOKI open.
        if notification.request.identifier.hasPrefix(WeatherNotice.prefix)
            || notification.request.identifier.hasPrefix(HouseholdSync.noticePrefix) {
            completionHandler([.banner, .sound, .list])
            return
        }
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
        let action = response.actionIdentifier
        let info = response.notification.request.content.userInfo
        DispatchQueue.main.async {
            Self.handle(action: action, info: info)
            completionHandler()
        }
    }

    @MainActor
    private static func handle(action: String, info: [AnyHashable: Any]) {
        if action.hasPrefix("mood."), let mood = DogMood(rawValue: String(action.dropFirst(5))) {
            let id = (info["dogID"] as? String).flatMap(UUID.init(uuidString:))
            DataController.shared.logMood(mood, dogIDs: id.map { [$0] } ?? DataController.shared.defaultDogIDs())
        } else if action.hasPrefix("potty.") {
            let ids = ((info["dogIDs"] as? [String]) ?? []).compactMap(UUID.init(uuidString:))
            let at = (info["at"] as? Double).map(Date.init(timeIntervalSince1970:)) ?? .now
            if let record = info["record"] as? String { PottyCheck.markHandled(record) }
            guard !ids.isEmpty else { return }
            switch action {
            case "potty.pee": DataController.shared.logBathroom(.pee, dogIDs: ids, at: at)
            case "potty.poop": DataController.shared.logBathroom(.poop, dogIDs: ids, at: at)
            case "potty.both":
                DataController.shared.logBathroom(.pee, dogIDs: ids, at: at)
                DataController.shared.logBathroom(.poop, dogIDs: ids, at: at)
            default: break
            }
        }
    }
}
