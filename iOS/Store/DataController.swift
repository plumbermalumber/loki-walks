import Foundation
import SwiftData

/// Owns the on-device database. Everything stays on this iPhone (and the paired watch).
@MainActor
final class DataController {
    static let shared = DataController()

    let container: ModelContainer

    private init() {
        do {
            container = try ModelContainer(for: Dog.self, Activity.self)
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

    func delete(_ activity: Activity) {
        context.delete(activity)
        save()
    }

    func save() {
        try? context.save()
        PhoneSync.shared.pushSnapshot()
    }

    func snapshot() -> WatchSnapshot {
        let all = records()
        var stats: [String: DogStats] = [:]
        let dogs = dogs()
        for dog in dogs {
            stats[dog.id.uuidString] = RewardEngine.stats(for: dog.id, goal: dog.goalMinutes, records: all)
        }
        return WatchSnapshot(dogs: dogs.map(\.info), stats: stats)
    }
}
