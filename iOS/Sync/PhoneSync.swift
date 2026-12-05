import Foundation
import WatchConnectivity

/// Talks to the paired Apple Watch. Directly between the two devices, no server.
final class PhoneSync: NSObject, WCSessionDelegate {
    static let shared = PhoneSync()

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Sends the dogs and their latest numbers to the watch. Only the newest copy is kept.
    func pushSnapshot() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        Task { @MainActor in
            let snapshot = DataController.shared.snapshot()
            guard let data = try? JSONCoding.encoder.encode(snapshot) else { return }
            try? session.updateApplicationContext([SyncKeys.snapshot: data])
        }
    }

    /// Sends a small copy of the background photo to the watch, once per photo.
    func sendBackgroundIfNeeded() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let defaults = UserDefaults.standard
        let stamp = defaults.integer(forKey: "themeStamp")
        guard defaults.string(forKey: AppTheme.key) == AppTheme.photo.rawValue,
              defaults.integer(forKey: Self.sentPhotoKey) != stamp,
              let data = try? Data(contentsOf: BackgroundPhoto.fileURL),
              let small = DogEditView.shrink(data, maxSide: 480) else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("watch-background-\(stamp).jpg")
        guard (try? small.write(to: url, options: .atomic)) != nil else { return }
        session.transferFile(url, metadata: [SyncKeys.background: stamp])
        defaults.set(stamp, forKey: Self.sentPhotoKey)
    }

    private static let sentPhotoKey = "watch.sentPhotoStamp"

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if activationState == .activated {
            pushSnapshot()
            DispatchQueue.main.async { self.sendBackgroundIfNeeded() }
        }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }

    /// A line from the watch to say out loud. The watch never uses its own speaker, so the iPhone
    /// says it: through headphones (wired or Bluetooth) when they're connected, else its speaker.
    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        guard let text = message[SyncKeys.speak] as? String else { replyHandler([:]); return }
        Voice.say(text)
        replyHandler(["spoke": true])
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if let raw = userInfo[SyncKeys.weather] as? String, let headsUp = WeatherHeadsUp(rawValue: raw) {
            WeatherNotice.post(headsUp)
            return
        }
        if let data = userInfo[SyncKeys.mood] as? Data,
           let mood = try? JSONCoding.decoder.decode(MoodPayload.self, from: data) {
            Task { @MainActor in
                DataController.shared.logMood(mood.mood, dogIDs: mood.dogIDs, date: mood.date)
            }
            return
        }
        guard let data = userInfo[SyncKeys.activity] as? Data,
              let record = try? JSONCoding.decoder.decode(ActivityRecord.self, from: data) else { return }
        Task { @MainActor in
            guard record.kind != .bathroom else {
                DataController.shared.insert(record)
                return
            }
            // A finished walk from the watch: save it (with any new reward), close its lock screen
            // timer in case the end signal was missed, and show the summary here too.
            let reward = DataController.shared.finish(record)
            WatchMirror.shared.watchWalkArrived(start: record.start)
            WatchMirror.shared.showSummary(PhoneSummary(record: record, reward: reward))
        }
    }
}
