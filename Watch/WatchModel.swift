import Foundation
import Observation
import WatchConnectivity
import WatchKit

/// Everything the watch app knows: the dogs from the phone, the selected dogs, and the latest finished session.
@Observable
final class WatchModel: NSObject {
    struct Summary {
        let record: ActivityRecord
        let reward: (badge: Badge, dogName: String)?
        let todayMinutes: Int
        let goal: Int
        let quip: String
    }

    static let shared = WatchModel()

    var snapshot: WatchSnapshot = .empty

    var metric: Bool { snapshot.metric ?? false }
    var selectedDogIDs: Set<UUID> = []
    var summary: Summary?
    var toast: String?
    /// A walk or jog that ended with no pee or poop logged. Asked about right after the summary.
    var pottyAsk: ActivityRecord?
    /// Pee or poop picked up by a wrist flick, waiting a moment so it can be cancelled.
    var pendingFlick: BathroomType?
    /// What was logged during the walk that's running now.
    private(set) var sessionBathrooms: Set<BathroomType> = []
    private var flickTask: Task<Void, Never>?
    let flicks = FlickDetector()

    let workout = WorkoutManager()

    private let snapshotKey = "watchSnapshot"
    private let selectionKey = "watchSelectedDogs"

    var saveToHealth: Bool {
        get { UserDefaults.standard.object(forKey: "saveToHealth") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "saveToHealth") }
    }

    var selectedDogs: [DogInfo] {
        let chosen = snapshot.dogs.filter { selectedDogIDs.contains($0.id) }
        return chosen.isEmpty ? Array(snapshot.dogs.prefix(1)) : chosen
    }

    var dogLabel: String {
        let names = selectedDogs.map(\.name)
        switch names.count {
        case 0: return "No dog yet"
        case 1: return names[0]
        case 2: return "\(names[0]) & \(names[1])"
        default: return "\(names.count) dogs"
        }
    }

    /// Progress for the first selected dog, for the small header.
    var headerStats: DogStats? {
        guard let dog = selectedDogs.first else { return nil }
        return snapshot.stats[dog.id.uuidString]?.current()
    }

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: snapshotKey),
           let saved = try? JSONCoding.decoder.decode(WatchSnapshot.self, from: data) {
            snapshot = saved
        }
        let ids = UserDefaults.standard.stringArray(forKey: selectionKey) ?? []
        selectedDogIDs = Set(ids.compactMap(UUID.init(uuidString:)))
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func toggleDog(_ id: UUID) {
        if selectedDogIDs.contains(id) { selectedDogIDs.remove(id) } else { selectedDogIDs.insert(id) }
        UserDefaults.standard.set(selectedDogIDs.map(\.uuidString), forKey: selectionKey)
    }

    // MARK: Actions

    func start(_ kind: ActivityKind, dogIDs: [UUID]? = nil) {
        if let dogIDs, !dogIDs.isEmpty { selectedDogIDs = Set(dogIDs) }
        do {
            workout.dogLabel = dogLabel
            workout.metric = metric
            workout.chime = snapshot.chime ?? ChimeSettings()
            try workout.start(kind)
            sessionBathrooms = []
            pottyAsk = nil
            WKInterfaceDevice.current().play(.start)
            startFlicks()
        } catch {
            toast = "Couldn't start. Check Health access in Settings."
        }
    }

    func finish() async {
        flicks.stop()
        cancelFlick()
        guard let result = await workout.end(saveToHealth: saveToHealth) else { return }
        let dogs = selectedDogs
        let record = ActivityRecord(
            dogIDs: dogs.map(\.id), kind: result.kind, start: result.start, end: result.end,
            activeSeconds: result.activeSeconds, distanceMeters: result.distanceMeters, source: .watch)
        let reward = apply(record, to: dogs)
        send(record)
        WKInterfaceDevice.current().play(reward == nil ? .stop : .success)
        let stats = dogs.first.flatMap { snapshot.stats[$0.id.uuidString] }
        summary = Summary(record: record, reward: reward,
                          todayMinutes: stats?.todayMinutes ?? record.minutes,
                          goal: stats?.goalMinutes ?? dogs.first?.goalMinutes ?? 60,
                          quip: Quips.done(record.kind))
        if (record.kind == .walk || record.kind == .jog), record.activeSeconds >= 120, sessionBathrooms.isEmpty {
            pottyAsk = record
        }
    }

    /// Answers the "Any pee or poop?" question after a walk.
    func answerPotty(_ types: [BathroomType]) {
        guard let record = pottyAsk else { return }
        pottyAsk = nil
        let at = record.end.addingTimeInterval(-1)
        for type in types { logBathroom(type, dogIDs: record.dogIDs, at: at) }
        if types.isEmpty {
            WKInterfaceDevice.current().play(.click)
            toast = "All good. Noted."
        }
    }

    // MARK: Wrist flick

    var flickEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "flick.enabled") }
        set {
            UserDefaults.standard.set(newValue, forKey: "flick.enabled")
            if newValue { startFlicks() } else { flicks.stop() }
        }
    }

    private func startFlicks() {
        guard flickEnabled, workout.isActive else { return }
        flicks.start(jogging: workout.kind == .jog) { [weak self] count in
            self?.flicked(count)
        }
    }

    /// Two quick flicks log a poop. A single flick does nothing, since arms swing a lot on a walk.
    /// (A pee is Double Tap.) Waits 3 seconds first, so a stray one can be cancelled.
    private func flicked(_ count: Int) {
        guard workout.isActive, pendingFlick == nil, count >= 2 else { return }
        let type: BathroomType = .poop
        pendingFlick = type
        WKInterfaceDevice.current().play(.directionDown)
        flickTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, !Task.isCancelled, self.pendingFlick == type else { return }
            self.pendingFlick = nil
            self.logBathroom(type)
        }
    }

    func cancelFlick() {
        flickTask?.cancel()
        flickTask = nil
        if pendingFlick != nil { WKInterfaceDevice.current().play(.retry) }
        pendingFlick = nil
    }

    func confirmFlick() {
        guard let type = pendingFlick else { return }
        flickTask?.cancel()
        pendingFlick = nil
        logBathroom(type)
    }

    func logBathroom(_ type: BathroomType, dogIDs: [UUID]? = nil, at now: Date = Date()) {
        let dogs = dogIDs.map { ids in snapshot.dogs.filter { ids.contains($0.id) } } ?? selectedDogs
        guard !dogs.isEmpty else { return }
        if workout.isActive { sessionBathrooms.insert(type) }
        let record = ActivityRecord(dogIDs: dogs.map(\.id), kind: .bathroom, start: now, end: now,
                                    activeSeconds: 0, bathroom: type, source: .watch)
        let reward = apply(record, to: dogs, duringWalk: workout.isActive)
        send(record)
        WKInterfaceDevice.current().play(.success)
        if let reward {
            toast = "New badge: \(reward.badge.title)! \(reward.badge.line)"
        } else {
            toast = Quips.bathroom(type)
        }
    }

    /// Sends a mood to the iPhone, where it's saved with the rest.
    /// Returns what to say back, like "Loki is happy. Noted, and approved."
    @discardableResult
    func logMood(_ mood: DogMood, dogIDs: [UUID]? = nil) -> String {
        let dogs = dogIDs.map { ids in snapshot.dogs.filter { ids.contains($0.id) } } ?? selectedDogs
        guard !dogs.isEmpty else { return "Add a dog on your iPhone first." }
        let payload = MoodPayload(dogIDs: dogs.map(\.id), mood: mood, date: .now)
        if WCSession.isSupported(), let data = try? JSONCoding.encoder.encode(payload) {
            // Queued and delivered even if the phone is out of range right now.
            WCSession.default.transferUserInfo([SyncKeys.mood: data])
        }
        UserDefaults.standard.set(mood.rawValue, forKey: "watch.lastMood")
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: "watch.lastMoodAt")
        WKInterfaceDevice.current().play(.success)
        let line = mood.reply(dogs.map(\.name).joined(separator: " and "))
        toast = line
        return line
    }

    // MARK: Private

    /// Updates the watch's own numbers right away, so it does not wait on the phone.
    /// Returns the first new badge, if any.
    private func apply(_ record: ActivityRecord, to dogs: [DogInfo], duringWalk: Bool = false) -> (badge: Badge, dogName: String)? {
        var reward: (badge: Badge, dogName: String)?
        for dog in dogs {
            let key = dog.id.uuidString
            var stats = (snapshot.stats[key] ?? DogStats(asOf: .now, todayMinutes: 0, goalMinutes: dog.goalMinutes,
                                                          streakBeforeToday: 0, totalMiles: 0, earned: [])).current()
            let fresh = RewardEngine.newBadges(for: record, stats: stats, birthday: dog.birthday, duringWalk: duringWalk)
            if reward == nil, let badge = fresh.first { reward = (badge, dog.name) }
            stats.add(record, newBadges: fresh)
            snapshot.stats[key] = stats
        }
        persist()
        return reward
    }

    private func send(_ record: ActivityRecord) {
        guard WCSession.isSupported(), let data = try? JSONCoding.encoder.encode(record) else { return }
        // Queued and delivered even if the phone is out of range right now.
        WCSession.default.transferUserInfo([SyncKeys.activity: data])
    }

    private func persist() {
        if let data = try? JSONCoding.encoder.encode(snapshot) {
            UserDefaults.standard.set(data, forKey: snapshotKey)
        }
    }

    private func receive(_ context: [String: Any]) {
        guard let data = context[SyncKeys.snapshot] as? Data,
              let incoming = try? JSONCoding.decoder.decode(WatchSnapshot.self, from: data) else { return }
        DispatchQueue.main.async {
            self.snapshot = incoming
            self.persist()
            LokiShortcuts.updateAppShortcutParameters()
        }
    }
}

extension WatchModel: WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        receive(session.receivedApplicationContext)
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        receive(applicationContext)
    }
}
