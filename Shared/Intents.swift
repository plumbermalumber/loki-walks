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
        .walk: "walk",
        .jog: "jog",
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
    case pee, poop

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Bathroom"
    static var caseDisplayRepresentations: [BathroomChoice: DisplayRepresentation] = [
        .pee: "pee",
        .poop: "poop"
    ]

    var type: BathroomType { self == .pee ? .pee : .poop }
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
        let text = try logBathroomForSiri(type.type, dog: dog, needsDog: { $dog.needsValueError("Which dog?") })
        return .result(dialog: dialog(text))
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
    return Quips.bathroom(type) + (name.map { " (\($0))" } ?? "")
}

struct EndActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "End the walk"
    static var description = IntentDescription("Ends the walk, jog or play session you're tracking and saves it.")
    static var openAppWhenRun: Bool = true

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
        _ = DataController.shared.finish(record)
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
                "\(.applicationName) start a \(\.$activity)"
            ],
            shortTitle: "Start a walk",
            systemImageName: "figure.walk")
        AppShortcut(
            intent: StartActivityIntent(),
            phrases: [
                "Walk \(\.$dog) with \(.applicationName)",
                "Take \(\.$dog) for a walk with \(.applicationName)",
                "Start a walk with \(\.$dog) in \(.applicationName)",
                "\(.applicationName) walk \(\.$dog)"
            ],
            shortTitle: "Walk a dog",
            systemImageName: "pawprint.fill")
        AppShortcut(
            intent: LogBathroomIntent(),
            phrases: [
                "Log a \(.applicationName) \(\.$type)",
                "Log \(.applicationName) \(\.$type)",
                "Log a \(\.$type) in \(.applicationName)",
                "Log \(\.$type) in \(.applicationName)",
                "\(.applicationName) log a \(\.$type)",
                "\(.applicationName) \(\.$type)"
            ],
            shortTitle: "Log bathroom",
            systemImageName: "drop.fill")
        AppShortcut(
            intent: LogPoopIntent(),
            phrases: [
                "Log a poop for \(\.$dog) in \(.applicationName)",
                "\(.applicationName) poop for \(\.$dog)"
            ],
            shortTitle: "Poop for a dog",
            systemImageName: "drop.circle")
        AppShortcut(
            intent: LogPeeIntent(),
            phrases: [
                "Log a pee for \(\.$dog) in \(.applicationName)",
                "\(.applicationName) pee for \(\.$dog)"
            ],
            shortTitle: "Pee for a dog",
            systemImageName: "drop")
        AppShortcut(
            intent: EndActivityIntent(),
            phrases: [
                "End the walk in \(.applicationName)",
                "Stop the walk in \(.applicationName)",
                "End \(.applicationName)",
                "\(.applicationName) end walk"
            ],
            shortTitle: "End walk",
            systemImageName: "stop.fill")
    }
}
