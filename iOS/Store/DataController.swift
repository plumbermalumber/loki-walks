import Foundation
import SwiftData

/// Owns the on-device database. Everything stays on this iPhone (and the paired watch).
@MainActor
final class DataController {
    static let shared = DataController()

    let container: ModelContainer

    /// True when data is syncing to the person's own iCloud.
    private(set) var iCloudSync = false

    private init() {
        let schema = Schema([Dog.self, Activity.self, WeightEntry.self, Vaccine.self])
        // Syncs to the person's own private iCloud, so a new iPhone gets everything back.
        // Falls back to on-device only if iCloud isn't available.
        if let cloud = try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)) {
            container = cloud
            iCloudSync = true
        } else if let local = try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, cloudKitDatabase: .none)) {
            container = local
        } else {
            fatalError("LOKI could not open its database.")
        }
    }

    /// Saves (or clears) the free-text note on an activity.
    func setNote(_ text: String, for activity: Activity) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        activity.note = trimmed.isEmpty ? nil : trimmed
        save()
    }

    func setNote(_ text: String, forRecordID id: UUID) {
        let match = FetchDescriptor<Activity>(predicate: #Predicate { $0.id == id })
        if let activity = try? context.fetch(match).first { setNote(text, for: activity) }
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
            let before = Set(RewardEngine.earned(in: mine, goal: dog.goalMinutes, birthday: dog.birthday).keys)
            let after = RewardEngine.earned(in: mine + [record], goal: dog.goalMinutes, birthday: dog.birthday).keys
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
        if let last = try? context.fetch(latest).first {
            if abs(last.pounds - pounds) < 0.05 { return }
            // Several changes on the same day count as one weigh-in.
            if Calendar.current.isDateInToday(last.date) { last.pounds = pounds; last.date = .now; return }
        }
        context.insert(WeightEntry(dogID: dog.id, pounds: pounds))
    }

    /// Profile facts for the health-profile badges.
    func profileFacts(for dog: Dog) -> ProfileFacts {
        let shots = vaccines(for: dog.id)
        return ProfileFacts(
            photoAddedAt: dog.photo == nil ? nil : (dog.photoAddedAt ?? dog.createdAt),
            profileFilledAt: dog.hasHealthProfile ? (dog.profileFilledAt ?? dog.createdAt) : nil,
            vaccineDates: shots.map(\.given),
            vaccineDueDates: shots.compactMap(\.due),
            weighInDates: weights(for: dog.id).map(\.date))
    }

    /// Every badge a dog has, from activity and from the profile.
    func allEarned(for dog: Dog, records: [ActivityRecord]) -> [Badge: Date] {
        let fromActivity = RewardEngine.earned(in: records, goal: dog.goalMinutes, birthday: dog.birthday)
        return fromActivity.merging(RewardEngine.profileBadges(profileFacts(for: dog))) { first, _ in first }
    }

    func vaccines(for dogID: UUID) -> [Vaccine] {
        let descriptor = FetchDescriptor<Vaccine>(predicate: #Predicate { $0.dogID == dogID },
                                                  sortBy: [SortDescriptor(\.given, order: .reverse)])
        return (try? context.fetch(descriptor)) ?? []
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
        LokiShortcuts.updateAppShortcutParameters()
    }

    func snapshot() -> WatchSnapshot {
        let all = records()
        var stats: [String: DogStats] = [:]
        let dogs = dogs()
        for dog in dogs {
            stats[dog.id.uuidString] = RewardEngine.stats(for: dog.id, goal: dog.goalMinutes, birthday: dog.birthday, records: all)
        }
        return WatchSnapshot(dogs: dogs.map(\.info), stats: stats,
                             metric: UserDefaults.standard.bool(forKey: Units.key))
    }
}
