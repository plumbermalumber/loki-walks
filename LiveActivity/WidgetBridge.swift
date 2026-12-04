import Foundation
import AppIntents
import WidgetKit

/// What the Home Screen widgets show, written by the app into the shared App Group.
struct WidgetSnapshot: Codable {
    var dogName: String = ""
    var lastPee: Date?
    var lastPoop: Date?
    var peesToday: Int = 0
    var poopsToday: Int = 0
    /// Today's latest mood, if one was logged.
    var moodRaw: String = ""
    var moodEmoji: String = ""
    var moodTitle: String = ""
    var moodAt: Date?
    var updated: Date = .now
}

/// The shared space between the LOKI app and its widgets. Only small, plain facts go in here.
enum WidgetBridge {
    static let group = "group.com.plumbermalumber.lokiwalks"
    static let snapshotKey = "widget.snapshot"
    static let queueKey = "widget.queue"

    static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

    static func load() -> WidgetSnapshot {
        guard let data = defaults?.data(forKey: snapshotKey),
              let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else { return WidgetSnapshot() }
        return snap
    }

    static func save(_ snapshot: WidgetSnapshot) {
        var plain = snapshot
        plain.updated = .distantPast
        guard let data = try? JSONEncoder().encode(plain) else { return }
        // Nothing new: leave the widgets alone.
        if defaults?.data(forKey: snapshotKey) == data { return }
        defaults?.set(data, forKey: snapshotKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// A tap that couldn't reach the app right away, saved until the app opens.
    struct Queued: Codable {
        var kind: String   // "pee", "poop" or "mood"
        var mood: String = ""
        var date: Date = .now
    }

    static func enqueue(_ item: Queued) {
        var items = queued()
        items.append(item)
        if let data = try? JSONEncoder().encode(items) { defaults?.set(data, forKey: queueKey) }
    }

    static func queued() -> [Queued] {
        guard let data = defaults?.data(forKey: queueKey),
              let items = try? JSONDecoder().decode([Queued].self, from: data) else { return [] }
        return items
    }

    static func drain() -> [Queued] {
        let items = queued()
        defaults?.removeObject(forKey: queueKey)
        return items
    }

    /// Shows the tap on the widget right away, before the app has saved it.
    static func optimistic(_ item: Queued) {
        var snap = load()
        switch item.kind {
        case "pee": snap.lastPee = item.date; snap.peesToday += 1
        case "poop": snap.lastPoop = item.date; snap.poopsToday += 1
        default:
            if let face = WidgetMoods.all.first(where: { $0.raw == item.mood }) {
                snap.moodRaw = face.raw; snap.moodEmoji = face.emoji; snap.moodTitle = face.title; snap.moodAt = item.date
            }
        }
        save(snap)
    }
}

/// The seven moods, for the widget (which can't see the app's own mood list).
/// Keep in step with DogMood in Shared/Mood.swift.
enum WidgetMoods {
    struct Face { let raw: String; let emoji: String; let title: String }
    static let all: [Face] = [
        Face(raw: "happy", emoji: "😄", title: "Happy"),
        Face(raw: "playful", emoji: "🤪", title: "Playful"),
        Face(raw: "calm", emoji: "😌", title: "Calm"),
        Face(raw: "tired", emoji: "😴", title: "Tired"),
        Face(raw: "anxious", emoji: "😟", title: "Anxious"),
        Face(raw: "grumpy", emoji: "😠", title: "Grumpy"),
        Face(raw: "unwell", emoji: "🤒", title: "Unwell")
    ]
}

/// The mood buttons on the Home Screen widget. Like the lock screen buttons, this runs inside the LOKI app.
struct WidgetMoodIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Log a mood from the widget"
    static var isDiscoverable: Bool = false
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Mood")
    var mood: String

    init() {}
    init(mood: String) { self.mood = mood }

    /// Set by the app at launch.
    nonisolated(unsafe) static var handler: (@MainActor (String) -> Void)?

    @MainActor
    func perform() async throws -> some IntentResult {
        let item = WidgetBridge.Queued(kind: "mood", mood: mood)
        WidgetBridge.optimistic(item)
        if let handler = Self.handler { handler(mood) } else { WidgetBridge.enqueue(item) }
        return .result()
    }
}
