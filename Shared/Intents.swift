import AppIntents
import Foundation

// Siri and Shortcuts. Works on Apple Watch and iPhone.
// Say things like "Start a LOKI walk", "Start a LOKI jog", "Start a LOKI play session",
// "Log a LOKI poop", "Log a LOKI pee", "End the walk in LOKI". With no dog named, it uses
// the dogs from last time (watch) or the dog showing in the app (iPhone).

enum ActivityChoice: String, AppEnum {
    case walk, jog, play

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Activity"
    static var caseDisplayRepresentations: [ActivityChoice: DisplayRepresentation] = [
        .walk: DisplayRepresentation(title: "walk", synonyms: ["stroll", "walkies"]),
        .jog: DisplayRepresentation(title: "jog", synonyms: ["run"]),
        .play: DisplayRepresentation(title: "play session", synonyms: ["play", "play time", "fetch"])
    ]

    var kind: ActivityKind {
        switch self {
        case .walk: return .walk
        case .jog: return .jog
        case .play: return .play
        }
    }
}

enum BathroomChoice: String, AppEnum {
    case pee, poop, both

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Bathroom"
    static var caseDisplayRepresentations: [BathroomChoice: DisplayRepresentation] = [
        .pee: DisplayRepresentation(title: "pee", synonyms: ["wee", "pee pee", "piddle", "tinkle"]),
        .poop: DisplayRepresentation(title: "poop", synonyms: ["poo", "number two", "dump"]),
        .both: DisplayRepresentation(title: "pee and poop", synonyms: ["both", "poop and pee"])
    ]

    var types: [BathroomType] {
        switch self {
        case .pee: return [.pee]
        case .poop: return [.poop]
        case .both: return [.pee, .poop]
        }
    }
}

private func dialog(_ text: String) -> IntentDialog {
    "\(text)"
}

/// A dog, so Siri can understand "Walk Biscuit" or "Log a poop for Juno".
struct DogEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Dog"
    static var defaultQuery = DogQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct DogQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [DogEntity] {
        await MainActor.run { allDogEntities().filter { identifiers.contains($0.id) } }
    }

    func suggestedEntities() async throws -> [DogEntity] {
        await MainActor.run { allDogEntities() }
    }
}

@MainActor
func allDogEntities() -> [DogEntity] {
    #if os(watchOS)
    return WatchModel.shared.snapshot.dogs.map { DogEntity(id: $0.id, name: $0.name) }
    #else
    return DataController.shared.dogs().map { DogEntity(id: $0.id, name: $0.name) }
    #endif
}

/// Who Siri means when no dog is named: on the watch, the dogs picked last time;
/// on the iPhone, the dog showing in the app.
@MainActor
func siriDefaultDogs() -> [DogEntity] {
    #if os(watchOS)
    return WatchModel.shared.selectedDogs.map { DogEntity(id: $0.id, name: $0.name) }
    #else
    let ids = DataController.shared.defaultDogIDs()
    return allDogEntities().filter { ids.contains($0.id) }
    #endif
}

struct StartActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Start a walk"
    static var description = IntentDescription("Starts tracking a walk, jog or play session for your dog.")
    static var openAppWhenRun: Bool = true
    /// Brings LOKI to the front before the walk starts (watchOS 26 and iOS 26), so Siri opens the
    /// app's walk screen instead of only the Live Activity. Like Workout, raising your wrist later
    /// goes back to the walk.
    @available(iOS 26.0, watchOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @Parameter(title: "Activity", default: .walk)
    var activity: ActivityChoice

    @Parameter(title: "Dog")
    var dog: DogEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let kind = activity.kind
        let dogs = allDogEntities()
        if dogs.isEmpty { return .result(dialog: dialog("Add a dog in LOKI on your iPhone first.")) }
        // No dog named: the same dogs as last time (or the one showing in the app), so
        // "Hey Siri, start a LOKI walk" just works without a follow-up question.
        let chosen = dog.map { [$0] } ?? siriDefaultDogs()
        guard !chosen.isEmpty else { throw $dog.needsValueError("Which dog is coming?") }
        let names = chosen.map(\.name).joined(separator: " & ")
        #if os(watchOS)
        let model = WatchModel.shared
        if model.workout.isActive { return .result(dialog: dialog("You're already tracking one.")) }
        model.summary = nil
        model.start(kind, dogIDs: chosen.map(\.id))
        #else
        let tracker = PhoneTracker.shared
        if tracker.isActive { return .result(dialog: dialog("You're already tracking one.")) }
        tracker.start(kind, dogIDs: chosen.map(\.id), dogNames: names)
        #endif
        return .result(dialog: dialog("\(kind.title) started for \(names). Have fun out there."))
    }
}

/// "Jog with Biscuit in LOKI"
struct StartJogIntent: AppIntent {
    static var title: LocalizedStringResource = "Start a jog with a dog"
    static var openAppWhenRun: Bool = true
    /// Brings LOKI to the front before the walk starts (watchOS 26 and iOS 26), so Siri opens the
    /// app's walk screen instead of only the Live Activity. Like Workout, raising your wrist later
    /// goes back to the walk.
    @available(iOS 26.0, watchOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @Parameter(title: "Dog")
    var dog: DogEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let intent = StartActivityIntent()
        intent.activity = .jog
        intent.dog = dog
        return try await intent.perform()
    }
}

/// "Play with Biscuit in LOKI"
struct StartPlayIntent: AppIntent {
    static var title: LocalizedStringResource = "Start play time with a dog"
    static var openAppWhenRun: Bool = true
    /// Brings LOKI to the front before the walk starts (watchOS 26 and iOS 26), so Siri opens the
    /// app's walk screen instead of only the Live Activity. Like Workout, raising your wrist later
    /// goes back to the walk.
    @available(iOS 26.0, watchOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @Parameter(title: "Dog")
    var dog: DogEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let intent = StartActivityIntent()
        intent.activity = .play
        intent.dog = dog
        return try await intent.perform()
    }
}

struct LogBathroomIntent: AppIntent {
    static var title: LocalizedStringResource = "Log a bathroom break"
    static var description = IntentDescription("Logs a pee or poop with the current time. Works in the middle of a walk too.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Type", default: .poop)
    var type: BathroomChoice

    @Parameter(title: "Dog")
    var dog: DogEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        var text = ""
        for kind in type.types {
            text = try logBathroomForSiri(kind, dog: dog, needsDog: { $dog.needsValueError("Which dog?") })
        }
        if type == .both { text = "Pee and poop logged. Productive outing." }
        return .result(dialog: dialog(text))
    }
}

/// "Log a happy mood in LOKI", "My dog seems tired in LOKI". Siri asks the mood if it wasn't said.
struct LogMoodIntent: AppIntent {
    static var title: LocalizedStringResource = "Log a mood"
    static var description = IntentDescription("Notes how your dog seems right now, for the mood chart.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Mood", requestValueDialog: "How does your dog seem?")
    var mood: DogMood

    @Parameter(title: "Dog")
    var dog: DogEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        #if os(watchOS)
        let line = WatchModel.shared.logMood(mood, dogIDs: dog.map { [$0.id] })
        return .result(dialog: dialog(line))
        #else
        let chosen = dog.map { [$0] } ?? siriDefaultDogs()
        guard !chosen.isEmpty else {
            if allDogEntities().isEmpty { return .result(dialog: dialog("Add a dog in LOKI first.")) }
            throw $dog.needsValueError("Which dog?")
        }
        DataController.shared.logMood(mood, dogIDs: chosen.map(\.id))
        return .result(dialog: dialog(mood.reply(chosen.map(\.name).joined(separator: " and "))))
        #endif
    }
}

/// "When did Biscuit last pee?" Answers out loud, nothing to tap.
struct LastBathroomIntent: AppIntent {
    static var title: LocalizedStringResource = "When was the last bathroom break"
    static var description = IntentDescription("Tells you when your dog last peed or pooped.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Type", default: .pee)
    var type: BathroomChoice

    @Parameter(title: "Dog")
    var dog: DogEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        #if os(watchOS)
        return .result(dialog: dialog("Ask Siri on your iPhone for that one."))
        #else
        let dogs = allDogEntities()
        guard let chosen = dog ?? siriDefaultDogs().first ?? dogs.first else {
            return .result(dialog: dialog("Add a dog in LOKI first."))
        }
        let records = DataController.shared.records().filter { $0.kind == .bathroom && $0.dogIDs.contains(chosen.id) }
        func last(_ t: BathroomType) -> String {
            guard let date = records.filter({ $0.bathroom == t }).map(\.end).max() else { return "no \(t == .pee ? "pee" : "poop") logged yet" }
            return "last \(t == .pee ? "peed" : "pooped") \(Format.ago(date).lowercased())"
        }
        let parts = type.types.map(last)
        return .result(dialog: dialog("\(chosen.name) \(parts.joined(separator: ", and "))."))
        #endif
    }
}

/// "Log a walk in LOKI" after the fact. Siri asks how many minutes.
struct LogPastActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Log a past walk"
    static var description = IntentDescription("Adds a walk, jog or play session that already happened, ending now.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Activity", default: .walk)
    var activity: ActivityChoice

    @Parameter(title: "Minutes", inclusiveRange: (1, 600), requestValueDialog: "How many minutes?")
    var minutes: Int

    @Parameter(title: "Dog")
    var dog: DogEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        #if os(watchOS)
        return .result(dialog: dialog("Ask Siri on your iPhone for that one."))
        #else
        let chosen = dog.map { [$0] } ?? siriDefaultDogs()
        guard !chosen.isEmpty else { throw $dog.needsValueError("Which dog?") }
        let end = Date()
        let record = ActivityRecord(dogIDs: chosen.map(\.id), kind: activity.kind,
                                    start: end.addingTimeInterval(-Double(minutes) * 60), end: end,
                                    activeSeconds: Double(minutes) * 60, source: .manual)
        _ = DataController.shared.finish(record)
        return .result(dialog: dialog("Logged a \(minutes) minute \(activity.kind.title.lowercased()) for \(chosen.map(\.name).joined(separator: " & ")). \(Quips.done(activity.kind))"))
        #endif
    }
}

/// "Log a poop for Biscuit"
struct LogPoopIntent: AppIntent {
    static var title: LocalizedStringResource = "Log a poop"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Dog")
    var dog: DogEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let text = try logBathroomForSiri(.poop, dog: dog, needsDog: { $dog.needsValueError("Which dog?") })
        return .result(dialog: dialog(text))
    }
}

/// "Log a pee for Biscuit"
struct LogPeeIntent: AppIntent {
    static var title: LocalizedStringResource = "Log a pee"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Dog")
    var dog: DogEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let text = try logBathroomForSiri(.pee, dog: dog, needsDog: { $dog.needsValueError("Which dog?") })
        return .result(dialog: dialog(text))
    }
}

/// Shared by the bathroom intents. Mid-walk it logs for the dogs on the walk;
/// otherwise, with more than one dog and none named, Siri asks which one.
@MainActor
private func logBathroomForSiri(_ type: BathroomType, dog: DogEntity?, needsDog: () throws -> Error) throws -> String {
    let dogs = allDogEntities()
    if dogs.isEmpty { return "Add a dog in LOKI on your iPhone first." }
    #if os(watchOS)
    let model = WatchModel.shared
    let walkDogs = model.workout.isActive ? model.selectedDogs.map(\.id) : []
    #else
    let walkDogs = PhoneTracker.shared.isActive ? PhoneTracker.shared.dogIDs : []
    #endif
    let ids: [UUID]
    if let dog {
        ids = [dog.id]
    } else if !walkDogs.isEmpty {
        ids = walkDogs
    } else if !siriDefaultDogs().isEmpty {
        ids = siriDefaultDogs().map(\.id)
    } else {
        throw try needsDog()
    }
    #if os(watchOS)
    model.logBathroom(type, dogIDs: ids)
    #else
    DataController.shared.logBathroom(type, dogIDs: ids)
    #endif
    let name = dog?.name ?? (ids.count == 1 ? dogs.first { $0.id == ids[0] }?.name : nil)
    return Quips.bathroom(type) + (name.map { " for \($0)" } ?? "") + "."
}

struct EndActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "End the walk"
    static var description = IntentDescription("Ends the walk, jog or play session you're tracking and saves it.")
    static var openAppWhenRun: Bool = true
    /// Brings LOKI to the front before the walk starts (watchOS 26 and iOS 26), so Siri opens the
    /// app's walk screen instead of only the Live Activity. Like Workout, raising your wrist later
    /// goes back to the walk.
    @available(iOS 26.0, watchOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        #if os(watchOS)
        let model = WatchModel.shared
        guard model.workout.isActive else { return .result(dialog: dialog("Nothing is being tracked right now.")) }
        await model.finish()
        guard let summary = model.summary else { return .result(dialog: dialog("Saved.")) }
        return .result(dialog: dialog(spoken(summary.record, metric: model.metric)))
        #else
        let tracker = PhoneTracker.shared
        guard tracker.isActive else { return .result(dialog: dialog("Nothing is being tracked right now.")) }
        let name = UserDefaults.standard.string(forKey: "walkerName") ?? ""
        guard let record = tracker.end(walker: name.isEmpty ? nil : name) else { return .result(dialog: dialog("Saved.")) }
        // The same summary as the End button, waiting on the live screen.
        tracker.endedElsewhere = PhoneSummary(record: record, reward: DataController.shared.finish(record))
        return .result(dialog: dialog(spoken(record, metric: UserDefaults.standard.bool(forKey: Units.key))))
        #endif
    }

    private func spoken(_ record: ActivityRecord, metric: Bool) -> String {
        var text = "\(record.kind.title) saved: \(record.minutes) minutes"
        if record.kind.tracksDistance, record.distanceMeters > 0 {
            text += ", \(Format.distance(record.distanceMeters, metric: metric).replacingOccurrences(of: " mi", with: " miles").replacingOccurrences(of: " km", with: " kilometers"))"
        }
        return text + ". \(Quips.done(record.kind))"
    }
}

struct LokiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartActivityIntent(),
            phrases: [
                "Start a \(.applicationName) \(\.$activity)",
                "Start \(.applicationName) \(\.$activity)",
                "Start a \(\.$activity) in \(.applicationName)",
                "Start a \(\.$activity) with \(.applicationName)",
                "Start \(.applicationName)",
                "\(.applicationName) start a \(\.$activity)",
                "\(.applicationName) \(\.$activity)",
                "Go for a \(\.$activity) with \(.applicationName)",
                "\(\.$activity) time in \(.applicationName)",
                "Walk the dog with \(.applicationName)",
                "Time for a walk in \(.applicationName)"
            ],
            shortTitle: "Start a walk",
            systemImageName: "figure.walk")
        AppShortcut(
            intent: StartActivityIntent(),
            phrases: [
                "Walk \(\.$dog) with \(.applicationName)",
                "Walk \(\.$dog) in \(.applicationName)",
                "\(.applicationName) walk with \(\.$dog)",
                "Start a \(.applicationName) walk with \(\.$dog)",
                "Take \(\.$dog) out with \(.applicationName)",
                "Take \(\.$dog) for a walk with \(.applicationName)",
                "Start a walk with \(\.$dog) in \(.applicationName)",
                "\(.applicationName) walk \(\.$dog)"
            ],
            shortTitle: "Walk a dog",
            systemImageName: "pawprint.fill")
        AppShortcut(
            intent: LogMoodIntent(),
            phrases: [
                "Log a \(\.$mood) mood in \(.applicationName)",
                "Log mood in \(.applicationName)",
                "Log a mood in \(.applicationName)",
                "\(.applicationName) mood \(\.$mood)",
                "My dog is \(\.$mood) in \(.applicationName)",
                "My dog seems \(\.$mood) in \(.applicationName)",
                "The dog is \(\.$mood) in \(.applicationName)",
                "Log \(\.$dog) mood in \(.applicationName)",
                "\(.applicationName) log a \(\.$mood) mood"
            ],
            shortTitle: "Log a mood",
            systemImageName: "heart.fill")
        AppShortcut(
            intent: StartPlayIntent(),
            phrases: [
                "Play with \(\.$dog) in \(.applicationName)",
                "Start play time with \(\.$dog) in \(.applicationName)",
                "\(.applicationName) play with \(\.$dog)",
                "Fetch with \(\.$dog) in \(.applicationName)"
            ],
            shortTitle: "Play with a dog",
            systemImageName: "tennisball.fill")
        AppShortcut(
            intent: LogBathroomIntent(),
            phrases: [
                "Log a \(.applicationName) \(\.$type)",
                "Log \(.applicationName) \(\.$type)",
                "Log a \(\.$type) in \(.applicationName)",
                "Log \(\.$type) in \(.applicationName)",
                "\(.applicationName) log a \(\.$type)",
                "\(.applicationName) \(\.$type)",
                "The dog did a \(\.$type) in \(.applicationName)",
                "Dog went \(\.$type) in \(.applicationName)",
                "\(.applicationName) the dog \(\.$type)"
            ],
            shortTitle: "Log bathroom",
            systemImageName: "drop.fill")
        AppShortcut(
            intent: LogPoopIntent(),
            phrases: [
                "Log a poop for \(\.$dog) in \(.applicationName)",
                "\(.applicationName) poop for \(\.$dog)",
                "Log a \(.applicationName) poop for \(\.$dog)",
                "\(\.$dog) pooped in \(.applicationName)",
                "\(\.$dog) did a poop in \(.applicationName)",
                "\(.applicationName) \(\.$dog) pooped",
                "\(.applicationName) \(\.$dog) poop"
            ],
            shortTitle: "Poop for a dog",
            systemImageName: "drop.circle")
        AppShortcut(
            intent: LogPeeIntent(),
            phrases: [
                "Log a pee for \(\.$dog) in \(.applicationName)",
                "\(.applicationName) pee for \(\.$dog)",
                "Log a \(.applicationName) pee for \(\.$dog)",
                "\(\.$dog) peed in \(.applicationName)",
                "\(\.$dog) did a pee in \(.applicationName)",
                "\(.applicationName) \(\.$dog) peed",
                "\(.applicationName) \(\.$dog) pee"
            ],
            shortTitle: "Pee for a dog",
            systemImageName: "drop")
        AppShortcut(
            intent: LastBathroomIntent(),
            phrases: [
                "When did my dog last \(\.$type) in \(.applicationName)",
                "When did the dog last \(\.$type) in \(.applicationName)",
                "Did my dog \(\.$type) in \(.applicationName)",
                "Last \(\.$type) in \(.applicationName)",
                "\(.applicationName) last \(\.$type)"
            ],
            shortTitle: "Last bathroom break",
            systemImageName: "clock.arrow.circlepath")
        AppShortcut(
            intent: LogPastActivityIntent(),
            phrases: [
                "Log a \(\.$activity) in \(.applicationName)",
                "Log a \(.applicationName) \(\.$activity)",
                "Log \(.applicationName) \(\.$activity)",
                "Add a \(\.$activity) to \(.applicationName)",
                "Add a \(.applicationName) \(\.$activity)",
                "\(.applicationName) log a \(\.$activity)",
                "We already went for a \(\.$activity) in \(.applicationName)"
            ],
            shortTitle: "Log a past walk",
            systemImageName: "plus.circle")
        AppShortcut(
            intent: EndActivityIntent(),
            phrases: [
                "End the walk in \(.applicationName)",
                "Stop the walk in \(.applicationName)",
                "End \(.applicationName)",
                "\(.applicationName) end walk",
                "\(.applicationName) we're home",
                "We're home in \(.applicationName)",
                "Finish the walk in \(.applicationName)"
            ],
            shortTitle: "End walk",
            systemImageName: "stop.fill")
    }
}
