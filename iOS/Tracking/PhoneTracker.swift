import Foundation
import CoreLocation
import Observation
import ActivityKit
import UserNotifications

/// Tracks a walk, jog or play session with just the iPhone, for anyone without an Apple Watch.
/// Distance comes from the phone's GPS and keeps counting with the screen off.
@Observable
final class PhoneTracker: NSObject, CLLocationManagerDelegate {
    static let shared = PhoneTracker()

    private(set) var kind: ActivityKind?
    /// A walk ended without the End button (by Siri). The live screen shows its summary next.
    var endedElsewhere: PhoneSummary?
    private(set) var dogIDs: [UUID] = []
    private(set) var startDate: Date?
    private(set) var distanceMeters: Double = 0
    private(set) var isPaused = false
    private(set) var authorization: CLAuthorizationStatus = .notDetermined

    var isActive: Bool { kind != nil }
    var locationDenied: Bool { authorization == .denied || authorization == .restricted }

    private let manager = CLLocationManager()
    private var accumulated: TimeInterval = 0
    private var resumedAt: Date?
    private var lastLocation: CLLocation?
    private var liveActivity: ActivityKit.Activity<LokiWalkAttributes>?
    /// So the watch mirror never closes the iPhone's own walk.
    var liveActivityID: String? { liveActivity?.id }
    private var lastLiveUpdate = Date.distantPast
    private var metric: Bool { UserDefaults.standard.bool(forKey: Units.key) }
    private var dogNames = ""
    private(set) var pees = 0
    private(set) var poops = 0
    private var voiceTimer: Timer?

    override init() {
        super.init()
        manager.delegate = self
        manager.activityType = .fitness
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        authorization = manager.authorizationStatus
    }

    /// Seconds spent moving, with pauses removed.
    func elapsed(at now: Date = .now) -> TimeInterval {
        accumulated + (resumedAt.map { now.timeIntervalSince($0) } ?? 0)
    }

    func start(_ kind: ActivityKind, dogIDs: [UUID], dogNames: String = "") {
        endedElsewhere = nil
        self.kind = kind
        self.dogIDs = dogIDs
        startDate = .now
        distanceMeters = 0
        pees = 0
        poops = 0
        accumulated = 0
        resumedAt = .now
        isPaused = false
        lastLocation = nil
        if kind.tracksDistance { startLocation() }
        Task { @MainActor in WalkWeather.shared.reset() }
        startLiveActivity(kind, dogNames: dogNames)
        self.dogNames = dogNames
        Task { @MainActor in HouseholdSync.shared.walkStarted(kind, dogIDs: dogIDs, dogs: dogNames) }
        scheduleChimes()
        // AirPods press to log, if it's switched on.
        Task { @MainActor in
            AirPodsPresses.shared.start(title: "LOKI \(kind.title.lowercased())")
            HeadGestures.shared.start()
        }
    }

    // MARK: Timer chime

    /// The chimes are set up as quiet local notifications, so they ring even with the screen off
    /// or LOKI closed, sound and vibrate exactly the way this iPhone is set, and show on the
    /// Apple Watch when the iPhone is locked. Pausing holds them; resuming picks up where it left off.
    private static let chimeIDs = (0..<40).map { "chime.\($0)" }

    private func scheduleChimes() {
        cancelChimes()
        guard let kind, !isPaused else { return }
        let settings = ChimeSettings.load()
        guard settings.applies(to: kind) else { return }
        let done = elapsed()
        let center = UNUserNotificationCenter.current()
        let marks = settings.marks().filter { $0 > done + 1 }.prefix(Self.chimeIDs.count)
        for (index, mark) in marks.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "\(Int(mark / 60)) minutes"
            content.body = ChimeSettings.line(minutes: Int(mark / 60), kind: kind, dog: dogNames)
            content.sound = settings.sound ? .default : nil
            content.threadIdentifier = "chime"
            content.interruptionLevel = .active
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: mark - done, repeats: false)
            center.add(UNNotificationRequest(identifier: Self.chimeIDs[index], content: content, trigger: trigger))
        }
        startVoice(settings, kind: kind)
    }

    /// Says the reminder out loud ("10 minutes of play") while LOKI is running, screen on or off.
    /// One timer for the next reminder only, instead of a check every second, to save battery.
    /// Pausing cancels it; resuming calls this again.
    private func startVoice(_ settings: ChimeSettings, kind: ActivityKind) {
        voiceTimer?.invalidate()
        voiceTimer = nil
        guard settings.speaks, !isPaused else { return }
        let done = elapsed()
        guard let mark = settings.marks().first(where: { $0 > done + 0.5 }) else { return }
        let timer = Timer(timeInterval: mark - done, repeats: false) { [weak self] _ in
            guard let self, self.kind == kind, !self.isPaused else { return }
            Voice.say(ChimeSettings.spoken(minutes: Int(mark / 60), kind: kind, dog: self.dogNames))
            self.startVoice(settings, kind: kind)
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        voiceTimer = timer
    }

    private func cancelChimes() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: Self.chimeIDs)
        voiceTimer?.invalidate()
        voiceTimer = nil
    }

    // MARK: Lock screen

    /// Shows the running timer on the lock screen and in the Dynamic Island.
    private func startLiveActivity(_ kind: ActivityKind, dogNames: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, let startDate else { return }
        let attributes = LokiWalkAttributes(kindTitle: kind.title, symbol: kind.symbol, kind: kind.rawValue,
                                            dogName: dogNames, start: startDate,
                                            tagline: LokiWalkAttributes.tagline(for: kind.rawValue))
        let state = LokiWalkAttributes.ContentState(distanceText: kind.tracksDistance ? Format.distance(0, metric: metric) : "")
        liveActivity = try? ActivityKit.Activity<LokiWalkAttributes>.request(attributes: attributes, content: .init(state: state, staleDate: nil), pushType: nil)
    }

    private func updateLiveActivity(force: Bool = false) {
        guard let liveActivity, force || kind?.tracksDistance == true else { return }
        guard force || Date().timeIntervalSince(lastLiveUpdate) > 15 else { return }
        lastLiveUpdate = Date()
        let state = LokiWalkAttributes.ContentState(
            distanceText: kind?.tracksDistance == true ? Format.distance(distanceMeters, metric: metric) : "",
            paused: isPaused, pees: pees, poops: poops)
        Task { await liveActivity.update(.init(state: state, staleDate: nil)) }
    }

    private func endLiveActivity() {
        guard let activity = liveActivity else { return }
        liveActivity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    /// Counts a pee or poop for the lock screen buttons.
    /// `push` is false when the lock screen button already updated the Live Activity itself.
    func noteBathroom(_ type: BathroomType, push: Bool = true) {
        if type == .pee { pees += 1 } else { poops += 1 }
        if push { updateLiveActivity(force: true) }
    }

    func togglePause() {
        guard isActive else { return }
        if isPaused {
            resumedAt = .now
            isPaused = false
            lastLocation = nil
            if kind?.tracksDistance == true { startLocation() }
            scheduleChimes()
        } else {
            accumulated = elapsed()
            resumedAt = nil
            isPaused = true
            manager.stopUpdatingLocation()
            cancelChimes()
        }
    }

    /// Stops tracking and returns the finished record (not yet saved).
    func end(walker: String?) -> ActivityRecord? {
        guard let kind, let startDate else { return nil }
        let record = ActivityRecord(
            dogIDs: dogIDs, kind: kind, start: startDate, end: .now,
            activeSeconds: elapsed(), distanceMeters: distanceMeters,
            source: .phone, walker: walker)
        reset()
        return record
    }

    func cancel() { reset() }

    private func reset() {
        if kind != nil {
            Task { @MainActor in
                HouseholdSync.shared.walkEnded()
                AirPodsPresses.shared.stop()
                HeadGestures.shared.stop()
            }
        }
        endLiveActivity()
        cancelChimes()
        dogNames = ""
        pees = 0
        poops = 0
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        kind = nil
        dogIDs = []
        startDate = nil
        distanceMeters = 0
        accumulated = 0
        resumedAt = nil
        isPaused = false
        lastLocation = nil
    }

    private func startLocation() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
    }

    // MARK: CLLocationManagerDelegate

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for location in locations {
            // Skip fuzzy fixes so GPS wobble doesn't add fake distance.
            guard !isPaused, location.horizontalAccuracy >= 0, location.horizontalAccuracy <= 25 else { continue }
            if let last = lastLocation {
                let step = location.distance(from: last)
                if step < 100 { distanceMeters += step }
            }
            lastLocation = location
        }
        updateLiveActivity()
        if isActive, let fix = locations.last { checkWeather(fix) }
    }

    /// About every 10 minutes during a walk, a quick look at the weather here. Rain or a storm
    /// rings a notification with the iPhone's own sound, which follows the ring switch and Focus.
    private func checkWeather(_ fix: CLLocation) {
        Task { @MainActor in
            guard let headsUp = await WalkWeather.shared.check(at: fix), self.isActive else { return }
            WeatherNotice.post(headsUp)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorization = manager.authorizationStatus
    }
}
