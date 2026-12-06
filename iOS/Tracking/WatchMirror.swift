import Foundation
import HealthKit
import ActivityKit
import Observation
import UIKit

/// When a walk, jog or play session starts on the Apple Watch, the watch wakes LOKI on the
/// iPhone with a mirrored copy of the workout. This shows it on the iPhone's lock screen and
/// Dynamic Island, and ends it when the watch finishes. Nothing is saved here: the watch
/// still sends the finished walk as usual. While LOKI is open, the iPhone shows its own live
/// screen for the watch's walk too (WatchWalkView).
@Observable
final class WatchMirror: NSObject, HKWorkoutSessionDelegate {
    static let shared = WatchMirror()

    @ObservationIgnored private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    /// The walk running on the watch right now, if any: what it is, when it started, who's on it.
    private(set) var latest: MirrorUpdate?
    /// The iPhone just asked the watch to start, and the watch hasn't answered yet.
    private(set) var starting = false
    /// The dogs picked on the iPhone, until the watch says who's on the walk.
    private var startingDogIDs: [UUID] = []
    /// Closed on the iPhone ("Close"). The walk goes on on the watch.
    var hidden = false
    /// The walk just ended on the watch and LOKI is open here: waiting a few seconds for the
    /// finished walk to arrive, so the live screen can turn into the summary.
    private(set) var wrapping = false
    /// The finished watch walk, shown as the summary on the iPhone too.
    var ended: PhoneSummary?

    /// The live screen (or its summary) should be up.
    var needsScreen: Bool { isLive || wrapping || ended != nil }

    /// The finished walk from the watch arrived. If LOKI is open and the walk just ended,
    /// the iPhone shows the summary too (the watch shows its own).
    @MainActor
    func showSummary(_ summary: PhoneSummary) {
        let fresh = Date().timeIntervalSince(summary.record.end) < 180
        let open = UIApplication.shared.applicationState == .active
        wrapping = false
        // The same walk can arrive twice. Show it once.
        guard fresh, open, !PhoneTracker.shared.isActive, shownID != summary.record.id else { return }
        shownID = summary.record.id
        shownAt = .now
        ended = summary
    }

    /// The summary was closed.
    func closeSummary() {
        ended = nil
        wrapping = false
    }

    @ObservationIgnored private var shownID: UUID?
    @ObservationIgnored private var shownAt = Date.distantPast

    /// True while a walk is running on the watch (or about to), for the iPhone's live screen.
    var isLive: Bool { latest != nil && !hidden }
    /// Connected to the watch's walk, so End and the log buttons reach it.
    var isConnected: Bool { session != nil }
    var dogIDs: [UUID] { latest?.dogIDs ?? startingDogIDs }

    /// The iPhone is starting this on the watch: show the live screen now, before the watch answers.
    func beginFromPhone(_ kind: ActivityKind, dogIDs: [UUID], names: String) {
        hidden = false
        // The watch already answered: it's live, nothing to wait for.
        guard session == nil else { return }
        starting = true
        startingDogIDs = dogIDs
        latest = MirrorUpdate(kind: kind, start: .now, dogName: names, distanceMeters: 0,
                              metric: UserDefaults.standard.bool(forKey: Units.key), paused: false, dogIDs: dogIDs)
    }

    /// The watch said a walk just started. Shows the live screen now. The workout copy arrives
    /// a moment later and connects End and the log buttons to the watch.
    func walkStartedOnWatch(_ update: MirrorUpdate) {
        guard session == nil, !PhoneTracker.shared.isActive, ended == nil else { return }
        // Already showing this walk (started from here).
        if let latest, !starting, abs(latest.start.timeIntervalSince(update.start)) < 5 { return }
        starting = false
        hidden = false
        shownAt = .now
        latest = update
    }

    /// The watch never answered: forget the walk that was about to start.
    func cancelStart() {
        guard starting, session == nil else { return }
        starting = false
        latest = nil
    }

    /// Sends End, or a pee or poop logged here, to the watch. False if the watch can't be reached.
    @discardableResult
    func send(_ command: PhoneCommand) async -> Bool {
        guard let session, let data = try? JSONCoding.encoder.encode(command) else { return false }
        do {
            _ = try await session.sendToRemoteWorkoutSession(data: data)
            return true
        } catch {
            return false
        }
    }
    private var liveActivity: ActivityKit.Activity<LokiWalkAttributes>?
    /// iOS only lets an app start a Live Activity while it's open. If the watch woke LOKI in
    /// the background and that was refused, this tries again the moment LOKI is opened.
    private var waitingToShow = false

    /// Call once at launch, so the iPhone is ready when the watch reaches out.
    func activate() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        store.workoutSessionMirroringStartHandler = { [weak self] mirrored in
            DispatchQueue.main.async { self?.attach(mirrored) }
        }
    }

    /// Called when LOKI comes to the front.
    func appBecameActive() {
        if waitingToShow { show() }
        // The watch's walk ended while LOKI was away and the end signal got lost: close it now.
        if let session, session.state == .ended || session.state == .stopped {
            finish()
        } else if let latest, !starting, session == nil,
                  MainActor.assumeIsolated({ Self.finishedOnWatch(since: latest.start) }) {
            finish()
        }
        if session == nil && liveActivity == nil { adoptOrClean() }
    }

    /// A finished walk from the watch, saved here, that ended after this one started.
    @MainActor
    private static func finishedOnWatch(since start: Date) -> Bool {
        DataController.shared.records().contains { $0.kind != .bathroom && $0.end > start && $0.start < start.addingTimeInterval(120) }
    }

    /// The watch's finished walk arrived: close the live screen and lock screen timer for it.
    /// Matched by overlap, not exact start times, which can differ by several seconds.
    func watchWalkArrived(start: Date, end: Date) {
        func same(_ began: Date) -> Bool { end > began && start < began.addingTimeInterval(120) }
        if let latest, !starting, same(latest.start) { finish() }
        for activity in strays() where same(activity.attributes.start) {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// Walk Live Activities that aren't the iPhone's own running walk.
    private func strays() -> [ActivityKit.Activity<LokiWalkAttributes>] {
        let keep = PhoneTracker.shared.liveActivityID
        return ActivityKit.Activity<LokiWalkAttributes>.activities.filter { $0.id != keep && $0.id != liveActivity?.id }
    }

    /// If LOKI was closed and reopened mid watch walk, it picks the lock screen timer back up
    /// so it can close it later. Only ones left over for hours are closed now.
    private func adoptOrClean() {
        for activity in strays() {
            if activity.attributes.start < Date().addingTimeInterval(-4 * 3600) {
                Task { await activity.end(nil, dismissalPolicy: .immediate) }
            } else if liveActivity == nil {
                liveActivity = activity
                // LOKI was reopened mid watch walk: the live screen picks it back up too.
                if latest == nil, let kind = ActivityKind(rawValue: activity.attributes.kind) {
                    latest = MirrorUpdate(kind: kind, start: activity.attributes.start, dogName: activity.attributes.dogName,
                                          distanceMeters: 0, metric: UserDefaults.standard.bool(forKey: Units.key), paused: false)
                }
            }
        }
    }

    private func attach(_ mirrored: HKWorkoutSession) {
        let start = mirrored.startDate ?? .now
        // A timer left from an earlier walk: close it, this is a new one.
        if let old = liveActivity, abs(old.attributes.start.timeIntervalSince(start)) > 5 {
            liveActivity = nil
            pees = 0
            poops = 0
            Task { await old.end(nil, dismissalPolicy: .immediate) }
        }
        session = mirrored
        mirrored.delegate = self
        toldHousehold = false
        // Started from this iPhone: keep the names picked here until the watch sends its own.
        // Or already heard about from the watch: keep its names too.
        let sameWalk = latest.map { abs($0.start.timeIntervalSince(start)) < 5 } ?? false
        let picked = starting || sameWalk ? latest : nil
        starting = false
        hidden = false
        latest = MirrorUpdate(kind: WorkoutKind.kind(for: mirrored.workoutConfiguration.activityType),
                              start: start, dogName: picked?.dogName ?? "", distanceMeters: 0,
                              metric: UserDefaults.standard.bool(forKey: Units.key), paused: false,
                              dogIDs: picked?.dogIDs)
        let title = "LOKI \(latest?.kind.title.lowercased() ?? "walk")"
        Task { @MainActor in
            AirPodsPresses.shared.start(title: title)
            HeadGestures.shared.start()
        }
        // The watch can't always get the weather itself: look it up here and send it over.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            await WeatherCheck.shared.updateWalkWeather()
        }
        // Give the watch a moment to send the dog's name, then show it either way.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.session != nil else { return }
            self.tellHousehold()
            guard self.liveActivity == nil else { return }
            self.show()
        }
    }

    private func show() {
        guard let latest, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        if let liveActivity {
            Task { await liveActivity.update(.init(state: state(latest), staleDate: nil)) }
            return
        }
        // A walk started on this iPhone already has its own.
        guard !PhoneTracker.shared.isActive else { return }
        let attributes = LokiWalkAttributes(kindTitle: latest.kind.title, symbol: latest.kind.symbol,
                                            kind: latest.kind.rawValue,
                                            dogName: latest.dogName.isEmpty ? "On your watch" : latest.dogName,
                                            start: latest.start,
                                            tagline: LokiWalkAttributes.tagline(for: latest.kind.rawValue))
        do {
            liveActivity = try ActivityKit.Activity<LokiWalkAttributes>.request(attributes: attributes, content: .init(state: state(latest), staleDate: nil),
                                                pushType: nil)
            waitingToShow = false
        } catch {
            waitingToShow = true
        }
    }

    private func state(_ update: MirrorUpdate) -> LokiWalkAttributes.ContentState {
        LokiWalkAttributes.ContentState(
            distanceText: update.kind.tracksDistance ? Format.distance(update.distanceMeters, metric: update.metric) : "",
            paused: update.paused, pees: pees, poops: poops)
    }

    /// Pees and poops logged on this iPhone (lock screen, live screen or AirPods) during this watch walk.
    private(set) var pees = 0
    private(set) var poops = 0

    func noteBathroom(_ type: BathroomType) {
        guard latest != nil else { return }
        if type == .pee { pees += 1 } else { poops += 1 }
    }

    /// Shows the new pee and poop counts on the lock screen.
    func refreshLockScreen() {
        if liveActivity != nil { show() }
    }

    /// Lets the rest of the household know a walk started on the watch. Once per walk.
    private var toldHousehold = false

    private func tellHousehold() {
        guard !toldHousehold, let latest else { return }
        toldHousehold = true
        let kind = latest.kind
        let dogs = latest.dogName
        let ids: [UUID]? = dogIDs.isEmpty ? nil : dogIDs
        Task { @MainActor in HouseholdSync.shared.walkStarted(kind, dogIDs: ids, dogs: dogs) }
    }

    private func finish() {
        // Was on screen: hold it for a moment, until the finished walk arrives for the summary.
        // Always called on the main thread.
        let open = MainActor.assumeIsolated { UIApplication.shared.applicationState == .active }
        if latest != nil, !hidden, !starting, open, ended == nil, Date().timeIntervalSince(shownAt) > 30 {
            wrapping = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(10))
                self.wrapping = false
            }
        }
        if toldHousehold {
            toldHousehold = false
            Task { @MainActor in HouseholdSync.shared.walkEnded() }
        }
        Task { @MainActor in
            if !PhoneTracker.shared.isActive {
                AirPodsPresses.shared.stop()
                HeadGestures.shared.stop()
            }
        }
        pees = 0
        poops = 0
        session = nil
        latest = nil
        starting = false
        startingDogIDs = []
        hidden = false
        waitingToShow = false
        guard let activity = liveActivity else { return }
        liveActivity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    // MARK: HKWorkoutSessionDelegate

    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState, date: Date) {
        DispatchQueue.main.async {
            guard self.session === workoutSession else { return }
            switch toState {
            case .ended, .stopped: self.finish()
            case .paused, .running:
                self.latest?.paused = toState == .paused
                self.show()
            default: break
            }
        }
    }

    /// A hiccup in the link to the watch isn't the end of the walk. Keep the lock screen timer
    /// running; it closes when the finished walk arrives from the watch.
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async { self.drop(workoutSession) }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        guard let last = data.last, var update = try? JSONCoding.decoder.decode(MirrorUpdate.self, from: last) else { return }
        DispatchQueue.main.async {
            guard self.session === workoutSession else { return }
            if update.ended == true { self.finish(); return }
            if update.dogIDs == nil { update.dogIDs = self.latest?.dogIDs }
            let first = self.latest?.dogName.isEmpty ?? true
            self.latest = update
            // The first message carries the dog's name, which is fixed once shown, so show it now.
            if first && self.liveActivity == nil { self.show() } else if self.liveActivity != nil { self.show() }
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?) {
        DispatchQueue.main.async { self.drop(workoutSession) }
    }

    /// Apple reports a mirrored walk ending as a disconnect sometimes, not a state change.
    /// The live screen stays (the walk may go on), and closes the moment the finished walk is
    /// saved here. A minute later it checks once more, in case that already happened.
    private func drop(_ workoutSession: HKWorkoutSession) {
        guard session === workoutSession else { return }
        session = nil
        if workoutSession.state == .ended || workoutSession.state == .stopped {
            finish()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in
            guard let self, self.session == nil, !self.starting, let latest = self.latest else { return }
            if MainActor.assumeIsolated({ Self.finishedOnWatch(since: latest.start) }) { self.finish() }
        }
    }
}

/// Matches a HealthKit workout type to a LOKI activity. Same rules as the watch.
enum WorkoutKind {
    static func kind(for type: HKWorkoutActivityType) -> ActivityKind {
        switch type {
        case .walking, .hiking: return .walk
        case .running: return .jog
        default: return .play
        }
    }
}
