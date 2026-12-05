import Foundation
import WatchConnectivity

/// Says a line out loud for the watch, but never through the watch's own little speaker
/// (it sounds rough). The iPhone says it instead: through its headphones (wired or Bluetooth,
/// like AirPods) when they're connected, otherwise its own speaker, which follows the silent
/// switch. Without the iPhone nearby the line stays silent; the on-screen message and the tap
/// on your wrist still happen.
enum Announcer {
    static func say(_ text: String, enabled: Bool) {
        guard enabled, !text.isEmpty, WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return }
        session.sendMessage([SyncKeys.speak: text], replyHandler: { _ in }, errorHandler: { _ in })
    }
}
