import Foundation
import UserNotifications

/// Posts a rain or storm heads up on the iPhone, for a walk on the iPhone or one on the watch.
/// It uses the standard notification sound, so it follows the ring switch, Focus and
/// Settings > Notifications > LOKI, like any other app. Shows on the watch too when the iPhone is locked.
enum WeatherNotice {
    static let prefix = "weather."

    static func post(_ headsUp: WeatherHeadsUp) {
        guard WalkWeather.alertsOn else { return }
        let content = UNMutableNotificationContent()
        content.title = headsUp.title
        content.body = headsUp.line
        content.sound = .default
        let request = UNNotificationRequest(identifier: prefix + headsUp.rawValue, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
