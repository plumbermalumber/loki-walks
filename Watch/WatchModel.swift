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
    /// Go up by one when a pee or poop is logged without touching its button (a wrist flick, the
    /// iPhone), so the walk screen's button bounces just like it does for a tap or Double Tap.
    private(set) var peePulse = 0
    private(set) var poopPulse = 0
    /// True from End until the summary is ready, so the walk screen stays up in between
    /// (instead of flashing the home pages).
    private(set) var wrapping = false
    @ObservationIgnored private var wrapAttempt: UUID?
    /// A badge earned during the walk (by a pee or poop), held for the end of the walk.
    @ObservationIgnored private var walkReward: (badge: Badge, dogName: String)?
    var toast: String?
    /// A walk or jog that ended with no pee or poop logged. Asked about right after the summary.
    var pottyAsk: ActivityRecord?
    /// What was logged during the walk that's running now.
    private(set) var sessionBathrooms: Set<BathroomType> = []
    let flicks = FlickDetector()

    let workout = WorkoutManager()

    private let snapshotKey = "watchSnapshot"
    /// One at a time, in order, so an older save never lands after a newer one.
    private let saveQueue = DispatchQueue(label: "loki.watch.save", qos: .utility)
    private let selectionKey = "watchSelectedDogs"

    var saveToHealth: Bool {
        get { UserDefaults.standard.object(forKey: "saveToHealth") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "saveToHealth") }
    }

    var selectedDogs: [DogInfo] {
        // Nobody picked yet: everyone. Most people with two dogs take both.
        let chosen = snapshot.dogs.filter { selectedDogIDs.contains($0.id) }
        return chosen.isEmpty ? snapshot.dogs : chosen
    }

    var dogLabel: String {
        let names = selectedDogs.map(\.name)
        return names.isEmpty ? "No dog yet" : DogNames.label(names)
    }

    /// For the watch's small screen: one name, two short names, or "3 dogs".
    var shortDogLabel: String {
        let names = selectedDogs.map(\.name)
        switch names.count {
        case 0: return "No dog yet"
        case 1: return names[0]
        case 2 where names[0].count + names[1].count <= 10: return "\(names[0]) & \(names[1])"
        default: return "\(names.count) dogs"
        }
    }

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: snapshotKey),
           let saved = try? JSONCoding.decoder.decode(WatchSnapshot.self, from: data) {
            snapshot = saved
        }
        let ids = UserDefaults.standard.stringArray(forKey: selectionKey) ?? []
        selectedDogIDs = Set(ids.compactMap(UUID.init(uuidString:)))
        workout.onRecovered = { [weak self] in self?.startFlicks() }
        workout.onPhoneCommand = { [weak self] command in self?.handle(command) }
    }

    /// From the iPhone's live screen: End ends the walk here (with the summary on the watch),
    /// and a pee or poop logged there counts here too, so the watch doesn't ask about it later.
    private func handle(_ command: PhoneCommand) {
        guard workout.isActive else { return }
        if let type = command.logged {
            sessionBathrooms.insert(type)
            pulse(type)
            WKInterfaceDevice.current().play(.success)
            toast = Quips.bathroom(type)
        }
        if let c = command.weatherC, let symbol = command.weatherSymbol {
            let name = command.weatherName ?? ""
            Task { @MainActor in WalkWeather.shared.apply(celsius: c, symbol: symbol, condition: name) }
        }
        if command.end == true {
            Task { await finish() }
        }
    }

    /// The dogs picked on the iPhone for a walk it started here. If the walk began a moment
    /// before they arrived, it switches to them.
    fileprivate func useStartDogs(_ ids: [UUID]) {
        let known = ids.filter { id in snapshot.dogs.contains { $0.id == id } }
        guard !known.isEmpty else { return }
        selectedDogIDs = Set(known)
        UserDefaults.standard.set(known.map(\.uuidString), forKey: selectionKey)
        if workout.isActive, let start = workout.startDate, Date().timeIntervalSince(start) < 120 {
            workout.dogLabel = dogLabel
            workout.dogIDs = selectedDogs.map(\.id)
            workout.sendToPhone(force: true)
        }
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Checks or unchecks a dog. At least one always stays checked.
    /// Works mid-walk too: whoever is checked when the walk ends gets the walk.
    func toggleDog(_ id: UUID) {
        var ids = Set(selectedDogs.map(\.id))
        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
        guard !ids.isEmpty else {
            WKInterfaceDevice.current().play(.failure)
            return
        }
        selectedDogIDs = ids
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: selectionKey)
        if workout.isActive {
            workout.dogLabel = dogLabel
            workout.dogIDs = selectedDogs.map(\.id)
            workout.sendToPhone(force: true)
        }
    }

    // MARK: Actions

    func start(_ kind: ActivityKind, dogIDs: [UUID]? = nil) {
        if let dogIDs, !dogIDs.isEmpty { selectedDogIDs = Set(dogIDs) }
        do {
            workout.dogLabel = dogLabel
            workout.dogIDs = selectedDogs.map(\.id)
            workout.metric = metric
            workout.chime = snapshot.chime ?? ChimeSettings()
            try workout.start(kind)
            sessionBathrooms = []
            walkReward = nil
            pottyAsk = nil
            WKInterfaceDevice.current().play(.start)
            startFlicks()
        } catch {
            toast = "Couldn't start. Check Health access."
        }
    }

    /// Always on the main thread, the same as HealthKit's "it ended" signal, so the two can
    /// never miss each other (which used to leave the saving spinner up forever).
    @MainActor
    func finish() async {
        guard !wrapping else { return }
        flicks.stop()
        wrapping = true
        let attempt = UUID()
        wrapAttempt = attempt
        // Escape hatch: whatever happens, the spinner never stays up longer than 10 seconds.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard let self, self.wrapping, self.wrapAttempt == attempt else { return }
            self.workout.forceStop()
            self.wrapping = false
        }
        defer { wrapping = false }
        guard let result = await workout.end(saveToHealth: saveToHealth) else { return }
        let dogs = selectedDogs
        let record = ActivityRecord(
            dogIDs: dogs.map(\.id), kind: result.kind, start: result.start, end: result.end,
            activeSeconds: result.activeSeconds, distanceMeters: result.distanceMeters, source: .watch)
        // A badge earned by a pee or poop during the walk shows now, with the rest.
        let reward = apply(record, to: dogs) ?? walkReward
        walkReward = nil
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
            toast = "Noted"
        }
    }

    /// Spoken lines ("Pee logged...", "10 minutes of play"), set on the iPhone in Activity timer.
    var voiceOn: Bool { snapshot.chime?.speaks ?? true }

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

    /// Two quick flicks log a poop right away, with the small popup and a strong double buzz,
    /// so it's clear without looking. A single flick does nothing. (A pee is Double Tap.)
    private func flicked(_ count: Int) {
        guard workout.isActive else { return }
        guard count >= 2 else {
            WKInterfaceDevice.current().play(.click)
            return
        }
        logBathroom(.poop)
        pulse(.poop)
        // A stronger buzz than a tap, felt even mid stride: a long one, then a short one.
        WKInterfaceDevice.current().play(.notification)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            WKInterfaceDevice.current().play(.directionUp)
        }
    }

    private func pulse(_ type: BathroomType) {
        if type == .pee { peePulse &+= 1 } else { poopPulse &+= 1 }
    }

    func logBathroom(_ type: BathroomType, dogIDs: [UUID]? = nil, at now: Date = Date()) {
        let dogs = dogIDs.map { ids in snapshot.dogs.filter { ids.contains($0.id) } } ?? selectedDogs
        guard !dogs.isEmpty else { return }
        // The tap is felt first, before any bookkeeping, so the button feels instant.
        WKInterfaceDevice.current().play(.success)
        if workout.isActive { sessionBathrooms.insert(type) }
        let record = ActivityRecord(dogIDs: dogs.map(\.id), kind: .bathroom, start: now, end: now,
                                    activeSeconds: 0, bathroom: type, source: .watch)
        let reward = apply(record, to: dogs, duringWalk: workout.isActive)
        send(record)
        if let reward, workout.isActive {
            // Rewards belong to the end of the walk: held for the summary.
            if walkReward == nil { walkReward = reward }
            toast = Quips.bathroom(type)
        } else if let reward {
            toast = Quips.badge(reward.badge.title)
        } else {
            toast = Quips.bathroom(type)
        }

        Announcer.say(Quips.spoken(type), enabled: voiceOn)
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
        toast = "\(mood.title) logged"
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

    /// Saved in the background, so taps never wait on the disk.
    private func persist() {
        let copy = snapshot
        let key = snapshotKey
        saveQueue.async {
            if let data = try? JSONCoding.encoder.encode(copy) {
                UserDefaults.standard.set(data, forKey: key)
            }
        }
    }

    private func receive(_ context: [String: Any]) {
        guard let data = context[SyncKeys.snapshot] as? Data,
              let incoming = try? JSONCoding.decoder.decode(WatchSnapshot.self, from: data) else { return }
        DispatchQueue.main.async {
            self.snapshot = incoming
            self.persist()
            if let names = incoming.names { CustomNames.all = names }
            // Same theme as the iPhone. Every screen's background follows it.
            if let theme = incoming.theme, UserDefaults.standard.string(forKey: AppTheme.key) != theme {
                UserDefaults.standard.set(theme, forKey: AppTheme.key)
            }
            if UserDefaults.standard.string(forKey: Voice.nameKey) != incoming.chime?.voiceName {
                UserDefaults.standard.set(incoming.chime?.voiceName, forKey: Voice.nameKey)
                Voice.refresh()
            }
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

    /// The dogs for a walk the iPhone is starting here.
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        startDogs(userInfo)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        startDogs(message)
    }

    private func startDogs(_ info: [String: Any]) {
        guard let raw = info[SyncKeys.startDogs] as? [String] else { return }
        let ids = raw.compactMap(UUID.init(uuidString:))
        DispatchQueue.main.async { self.useStartDogs(ids) }
    }

    /// The iPhone's background photo, made small for the watch. The file is only there until this
    /// returns, so it's saved right away; then every background redraws with it.
    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard file.metadata?[SyncKeys.background] != nil, let data = try? Data(contentsOf: file.fileURL) else { return }
        try? data.write(to: BackgroundPhoto.fileURL, options: .atomic)
        DispatchQueue.main.async {
            UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "themeStamp") + 1, forKey: "themeStamp")
        }
    }
}
