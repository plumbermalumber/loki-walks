import Foundation
import SwiftData

/// Owns the on-device database. Everything stays on this iPhone (and the paired watch).
@MainActor
final class DataController {
    static let shared = DataController()

    let container: ModelContainer

    private init() {
        do {
            container = try ModelContainer(for: Dog.self, Activity.self, WeightEntry.self)
        } catch {
            fatalError("LOKI could not open its database: \(error)")
        }
    }

    var context: ModelContext { container.mainContext }

    func dogs() -> [Dog] {
        (try? context.fetch(FetchDescriptor<Dog>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
    }

    func records() -> [ActivityRecord] {
        ((try? context.fetch(FetchDescriptor<Activity>())) ?? []).map(\.record)
    }

    /// Adds a record unless one with the same id already exists (the watch can resend).
    func insert(_ record: ActivityRecord) {
        let id = record.id
        let existing = FetchDescriptor<Activity>(predicate: #Predicate { $0.id == id })
        if ((try? context.fetchCount(existing)) ?? 0) > 0 { return }
        context.insert(Activity(record: record))
        save()
    }

    /// Saves a record and returns the first badge it unlocked, if any.
    /// Compares every dog's badges before and after, so nothing is missed.
    @discardableResult
    func finish(_ record: ActivityRecord) -> (badge: Badge, dogName: String)? {
        let all = records()
        var reward: (badge: Badge, dogName: String)?
        for dog in dogs() where record.dogIDs.contains(dog.id) {
            let mine = all.filter { $0.dogIDs.contains(dog.id) }
            let before = Set(RewardEngine.earned(in: mine, goal: dog.goalMinutes).keys)
            let after = RewardEngine.earned(in: mine + [record], goal: dog.goalMinutes).keys
            if reward == nil, let badge = Badge.allCases.first(where: { after.contains($0) && !before.contains($0) }) {
                reward = (badge, dog.name)
            }
        }
        insert(record)
        return reward
    }

    /// The dog the iPhone is showing, or the first dog.
    func defaultDogIDs() -> [UUID] {
        let all = dogs()
        let selected = UserDefaults.standard.string(forKey: Selection.key) ?? ""
        if let dog = all.first(where: { $0.id.uuidString == selected }) ?? all.first { return [dog.id] }
        return []
    }

    @discardableResult
    func logBathroom(_ type: BathroomType, dogIDs: [UUID]) -> (badge: Badge, dogName: String)? {
        let now = Date()
        let name = UserDefaults.standard.string(forKey: "walkerName") ?? ""
        return finish(ActivityRecord(dogIDs: dogIDs, kind: .bathroom, start: now, end: now, activeSeconds: 0,
                                     bathroom: type, source: .phone, walker: name.isEmpty ? nil : name))
    }

    func delete(_ activity: Activity) {
        context.delete(activity)
        save()
    }

    /// Logs a weigh-in when the weight is new or has changed.
    func logWeight(_ pounds: Double, for dog: Dog) {
        let id = dog.id
        var latest = FetchDescriptor<WeightEntry>(predicate: #Predicate { $0.dogID == id },
                                                  sortBy: [SortDescriptor(\.date, order: .reverse)])
        latest.fetchLimit = 1
        if let last = try? context.fetch(latest).first, abs(last.pounds - pounds) < 0.05 { return }
        context.insert(WeightEntry(dogID: dog.id, pounds: pounds))
    }

    func weights(for dogID: UUID) -> [WeightEntry] {
        let descriptor = FetchDescriptor<WeightEntry>(predicate: #Predicate { $0.dogID == dogID },
                                                      sortBy: [SortDescriptor(\.date)])
        return (try? context.fetch(descriptor)) ?? []
    }

    func save() {
        try? context.save()
        PhoneSync.shared.pushSnapshot()
        Reminders.reschedule()
    }

    func snapshot() -> WatchSnapshot {
        let all = records()
        var stats: [String: DogStats] = [:]
        let dogs = dogs()
        for dog in dogs {
            stats[dog.id.uuidString] = RewardEngine.stats(for: dog.id, goal: dog.goalMinutes, records: all)
        }
        return WatchSnapshot(dogs: dogs.map(\.info), stats: stats,
                             metric: UserDefaults.standard.bool(forKey: Units.key))
    }
}
