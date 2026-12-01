import AppIntents
import Foundation

// Siri and Shortcuts. Works on Apple Watch and iPhone.
// Say things like "Start a walk in LOKI", "Log a poop in LOKI", "End the walk in LOKI".

enum ActivityChoice: String, AppEnum {
    case walk, jog, play

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Activity"
    static var caseDisplayRepresentations: [ActivityChoice: DisplayRepresentation] = [
        .walk: "walk",
        .jog: "jog",
        .play: "play session"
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

struct StartActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Start a walk"
    static var description = IntentDescription("Starts tracking a walk, jog or play session for your dog.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Activity", default: .walk)
    var activity: ActivityChoice

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let kind = activity.kind
        #if os(watchOS)
        let model = WatchModel.shared
        if model.workout.isActive { return .result(dialog: dialog("You're already tracking one.")) }
        if model.snapshot.dogs.isEmpty { return .result(dialog: dialog("Add a dog in LOKI on your iPhone first.")) }
        model.summary = nil
        model.start(kind)
        return .result(dialog: dialog("\(kind.title) started for \(model.dogLabel). Have fun out there."))
        #else
        let tracker = PhoneTracker.shared
        if tracker.isActive { return .result(dialog: dialog("You're already tracking one.")) }
        let dogs = DataController.shared.defaultDogIDs()
        if dogs.isEmpty { return .result(dialog: dialog("Add a dog in LOKI first.")) }
        tracker.start(kind, dogIDs: dogs)
        return .result(dialog: dialog("\(kind.title) started. Have fun out there."))
        #endif
    }
}

struct LogBathroomIntent: AppIntent {
    static var title: LocalizedStringResource = "Log a bathroom break"
    static var description = IntentDescription("Logs a pee or poop with the current time. Works in the middle of a walk too.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Type", default: .poop)
    var type: BathroomChoice

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        #if os(watchOS)
        let model = WatchModel.shared
        if model.snapshot.dogs.isEmpty { return .result(dialog: dialog("Add a dog in LOKI on your iPhone first.")) }
        model.logBathroom(type.type)
        #else
        let dogs = PhoneTracker.shared.isActive ? PhoneTracker.shared.dogIDs : DataController.shared.defaultDogIDs()
        if dogs.isEmpty { return .result(dialog: dialog("Add a dog in LOKI first.")) }
        DataController.shared.logBathroom(type.type, dogIDs: dogs)
        #endif
        return .result(dialog: dialog(Quips.bathroom(type.type)))
    }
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
                "Start a \(\.$activity) in \(.applicationName)",
                "Start a \(\.$activity) with \(.applicationName)",
                "Start \(.applicationName)",
                "\(.applicationName) start a \(\.$activity)"
            ],
            shortTitle: "Start a walk",
            systemImageName: "figure.walk")
        AppShortcut(
            intent: LogBathroomIntent(),
            phrases: [
                "Log a \(\.$type) in \(.applicationName)",
                "Log \(\.$type) in \(.applicationName)",
                "\(.applicationName) log a \(\.$type)",
                "\(.applicationName) \(\.$type)"
            ],
            shortTitle: "Log bathroom",
            systemImageName: "drop.fill")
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
