import Foundation

/// Keeps the Home Screen widgets up to date, and saves widget taps that arrived while the app was closed.
@MainActor
enum WidgetWriter {
    /// Writes the current dog's last pee, last poop and today's mood for the widgets.
    static func refresh() {
        let data = DataController.shared
        guard let id = data.defaultDogIDs().first, let dog = data.dogs().first(where: { $0.id == id }) else {
            WidgetBridge.save(WidgetSnapshot())
            return
        }
        let cal = Calendar.current
        let breaks = data.records().filter { $0.kind == .bathroom && $0.dogIDs.contains(id) }
        let pees = breaks.filter { $0.bathroom == .pee }.map(\.end)
        let poops = breaks.filter { $0.bathroom == .poop }.map(\.end)
        var snap = WidgetSnapshot()
        snap.dogName = dog.name
        snap.lastPee = pees.max()
        snap.lastPoop = poops.max()
        snap.peesToday = pees.filter { cal.isDateInToday($0) }.count
        snap.poopsToday = poops.filter { cal.isDateInToday($0) }.count
        if let mood = data.moods().first(where: { $0.dogID == id && cal.isDateInToday($0.date) }) {
            snap.moodRaw = mood.mood.rawValue
            snap.moodEmoji = mood.mood.emoji
            snap.moodTitle = mood.mood.title
            snap.moodAt = mood.date
        }
        WidgetBridge.save(snap)
    }

    /// Saves any widget taps that couldn't reach the app at the time.
    static func drainQueue() {
        let items = WidgetBridge.drain()
        guard !items.isEmpty else { return }
        let data = DataController.shared
        let ids = data.defaultDogIDs()
        guard !ids.isEmpty else { return }
        for item in items {
            switch item.kind {
            case "pee": data.logBathroom(.pee, dogIDs: ids, at: item.date)
            case "poop": data.logBathroom(.poop, dogIDs: ids, at: item.date)
            default:
                if let mood = DogMood(rawValue: item.mood) { data.logMood(mood, dogIDs: ids, date: item.date) }
            }
        }
    }
}
