import Foundation
import WatchConnectivity
import CoreLocation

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
        // The watch couldn't get the weather itself: look it up here and send it back.
        if let place = message[SyncKeys.weatherAsk] as? [Double], place.count == 2 {
            let location = CLLocation(latitude: place[0], longitude: place[1])
            Task { @MainActor in
                guard let found = await WalkWeather.lookUp(location) else { replyHandler([:]); return }
                // The iPhone's own live screen for the watch's walk shows it too.
                WalkWeather.shared.apply(celsius: found.celsius, symbol: found.symbol, condition: found.condition)
                replyHandler(["c": found.celsius, "s": found.symbol, "n": found.condition])
            }
            return
        }
        // A walk just started on the watch: bring up the live screen.
        if let data = message[SyncKeys.walkLive] as? Data,
           let update = try? JSONCoding.decoder.decode(MirrorUpdate.self, from: data) {
            DispatchQueue.main.async { WatchMirror.shared.walkStartedOnWatch(update) }
            replyHandler([:])
            return
        }
        guard let text = message[SyncKeys.speak] as? String else { replyHandler([:]); return }
        Voice.say(text)
        replyHandler(["spoke": true])
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if let data = userInfo[SyncKeys.flickLab] as? Data {
            FlickLabStore.add(data)
            return
        }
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
            let held = LiveLog.takeHeld()
            let reward = DataController.shared.finish(record) ?? held
            WatchMirror.shared.watchWalkArrived(start: record.start, end: record.end)
            WatchMirror.shared.showSummary(PhoneSummary(record: record, reward: reward))
        }
    }
}
