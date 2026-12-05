import Foundation
import HealthKit
import WatchConnectivity

/// Checks on the Apple Watch side of LOKI and can start a session on the watch from the iPhone.
enum WatchLauncher {
    private static let store = HKHealthStore()

    struct Status {
        var supported: Bool
        var paired: Bool
        var appInstalled: Bool
        var reachable: Bool

        var summary: String {
            if !supported { return "This iPhone can't talk to an Apple Watch." }
            if !paired { return "No Apple Watch is paired with this iPhone." }
            if !appInstalled { return "LOKI isn't installed on your watch yet." }
            return reachable ? "Connected. LOKI is open on your watch." : "Installed. Open LOKI on your watch to connect."
        }

        var canStartOnWatch: Bool { supported && paired && appInstalled }
    }

    static func status() -> Status {
        guard WCSession.isSupported() else { return Status(supported: false, paired: false, appInstalled: false, reachable: false) }
        let session = WCSession.default
        guard session.activationState == .activated else {
            return Status(supported: true, paired: false, appInstalled: false, reachable: false)
        }
        return Status(supported: true, paired: session.isPaired,
                      appInstalled: session.isWatchAppInstalled, reachable: session.isReachable)
    }

    /// Tells the watch which dogs are on the walk it's about to start: right away if LOKI is open
    /// there, and queued too in case it isn't yet.
    static func sendDogs(_ ids: [UUID]) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let payload: [String: Any] = [SyncKeys.startDogs: ids.map(\.uuidString)]
        if session.isReachable { session.sendMessage(payload, replyHandler: nil, errorHandler: nil) }
        session.transferUserInfo(payload)
    }

    /// Opens LOKI on the watch and starts the chosen activity there.
    static func start(_ kind: ActivityKind, completion: @escaping (Bool) -> Void) {
        let config = HKWorkoutConfiguration()
        switch kind {
        case .walk: config.activityType = .walking
        case .jog: config.activityType = .running
        default: config.activityType = .play
        }
        config.locationType = kind.tracksDistance ? .outdoor : .unknown
        store.startWatchApp(with: config) { success, _ in
            DispatchQueue.main.async { completion(success) }
        }
    }
}
