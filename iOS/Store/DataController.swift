import Foundation
import SwiftData
import UIKit

/// Owns the on-device database. Everything stays on this iPhone (and the paired watch).
@MainActor
final class DataController {
    static let shared = DataController()

    let container: ModelContainer

    /// True when data is syncing to the person's own iCloud.
    private(set) var iCloudSync = false

    private init() {
        let schema = Schema([Dog.self, Activity.self, WeightEntry.self, Vaccine.self, VetRecord.self, MoodEntry.self,
                             CareItem.self, CareLog.self, BehaviorNote.self])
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
        afterInsert(record)
    }

    /// A pee or poop clears any pending "any pee or poop?" question. A walk or jog that ends
    /// with none logged, while LOKI isn't on screen, asks with a notification.
    private func afterInsert(_ record: ActivityRecord) {
        if record.kind == .bathroom {
            Reminders.cancelPottyQuestions()
            return
        }
        guard UIApplication.shared.applicationState != .active,
              PottyCheck.needsAsking(record, in: records()) else { return }
        let names = dogs().filter { record.dogIDs.contains($0.id) }.map(\.name).joined(separator: " & ")
        Reminders.askAboutPotty(after: record, names: names.isEmpty ? "your dog" : names)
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
        // New walks and potty breaks move the reminders (the potty pattern above all).
        Reminders.reschedule()
        return reward
    }

    /// Logs a mood for each dog, now.
    func logMood(_ mood: DogMood, dogIDs: [UUID], note: String = "", date: Date = .now) {
        for id in dogIDs { context.insert(MoodEntry(dogID: id, mood: mood, date: date, note: note)) }
        // save() also sends it to the household, the watch and the widgets.
        save()
    }

    func moods() -> [MoodEntry] {
        (try? context.fetch(FetchDescriptor<MoodEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
    }

    /// Logs a pee or poop at a given time, for example during a walk that just ended.
    func logBathroom(_ type: BathroomType, dogIDs: [UUID], at date: Date) {
        let name = UserDefaults.standard.string(forKey: "walkerName") ?? ""
        _ = finish(ActivityRecord(dogIDs: dogIDs, kind: .bathroom, start: date, end: date, activeSeconds: 0,
                                  bathroom: type, source: .phone, walker: name.isEmpty ? nil : name))
    }

    /// Logs a weight for a dog, keeping the profile weight in step.
    func logWeight(_ pounds: Double, dogID: UUID, date: Date = .now) {
        guard pounds > 0 else { return }
        context.insert(WeightEntry(dogID: dogID, pounds: pounds, date: date))
        if let dog = dogs().first(where: { $0.id == dogID }) { dog.weightLb = pounds }
        save()
    }

    /// The usual group: everyone at first, then whoever came along last time.
    func defaultDogIDs() -> [UUID] {
        let all = dogs()
        return Pack.usual(from: all.map(\.id))
    }

    @discardableResult
    func logBathroom(_ type: BathroomType, dogIDs: [UUID]) -> (badge: Badge, dogName: String)? {
        let now = Date()
        let name = UserDefaults.standard.string(forKey: "walkerName") ?? ""
        return finish(ActivityRecord(dogIDs: dogIDs, kind: .bathroom, start: now, end: now, activeSeconds: 0,
                                     bathroom: type, source: .phone, walker: name.isEmpty ? nil : name))
    }

    // MARK: Household sharing

    /// Adds or updates a record that came from someone else in the household.
    /// `household`: set when it came through household sharing (not a sitter pass).
    func applyRemote(kind: String, json: Data, household: UUID? = nil) {
        let decoder = JSONCoding.decoder
        switch kind {
        case "dog":
            guard let p = try? decoder.decode(DogPayload.self, from: json) else { return }
            let id = p.id
            let existing = try? context.fetch(FetchDescriptor<Dog>(predicate: #Predicate { $0.id == id })).first
            let dog = existing ?? { let d = Dog(name: p.name); d.id = p.id; context.insert(d); return d }()
            p.apply(to: dog)
            // Came from someone else in a household: remembered, so it can leave if sharing stops.
            if existing == nil, let household {
                dog.sharedFrom = household.uuidString
            }
        case "activity":
            guard let r = try? decoder.decode(ActivityRecord.self, from: json) else { return }
            let id = r.id
            if let existing = try? context.fetch(FetchDescriptor<Activity>(predicate: #Predicate { $0.id == id })).first {
                context.delete(existing)
            }
            context.insert(Activity(record: r))
        case "weight":
            guard let p = try? decoder.decode(WeightPayload.self, from: json) else { return }
            let id = p.id
            let existing = try? context.fetch(FetchDescriptor<WeightEntry>(predicate: #Predicate { $0.id == id })).first
            let entry = existing ?? { let w = WeightEntry(dogID: p.dogID, pounds: p.pounds, date: p.date); w.id = p.id; context.insert(w); return w }()
            entry.dogID = p.dogID; entry.date = p.date; entry.pounds = p.pounds
        case "vaccine":
            guard let p = try? decoder.decode(VaccinePayload.self, from: json) else { return }
            let id = p.id
            let existing = try? context.fetch(FetchDescriptor<Vaccine>(predicate: #Predicate { $0.id == id })).first
            let shot = existing ?? { let v = Vaccine(dogID: p.dogID, name: p.name, given: p.given, due: p.due); v.id = p.id; context.insert(v); return v }()
            shot.dogID = p.dogID; shot.name = p.name; shot.given = p.given; shot.due = p.due; shot.note = p.note
        default:
            break
        }
    }

    /// Removes a record someone else in the household deleted.
    func deleteRemote(id: UUID) {
        if let dog = try? context.fetch(FetchDescriptor<Dog>(predicate: #Predicate { $0.id == id })).first { context.delete(dog) }
        if let a = try? context.fetch(FetchDescriptor<Activity>(predicate: #Predicate { $0.id == id })).first { context.delete(a) }
        if let w = try? context.fetch(FetchDescriptor<WeightEntry>(predicate: #Predicate { $0.id == id })).first { context.delete(w) }
        if let v = try? context.fetch(FetchDescriptor<Vaccine>(predicate: #Predicate { $0.id == id })).first { context.delete(v) }
    }

    /// What another phone in the household may delete here: only things about dogs this iPhone
    /// shares. Never one of your own dogs, and never anything about a dog you keep private.
    func householdMayDelete(_ id: UUID) -> Bool {
        if let dog = try? context.fetch(FetchDescriptor<Dog>(predicate: #Predicate { $0.id == id })).first {
            return !dog.sharedFrom.isEmpty
        }
        let shared = Set(dogs().filter(\.inHousehold).map(\.id))
        if let a = try? context.fetch(FetchDescriptor<Activity>(predicate: #Predicate { $0.id == id })).first {
            return !shared.isDisjoint(with: a.dogIDs)
        }
        if let w = try? context.fetch(FetchDescriptor<WeightEntry>(predicate: #Predicate { $0.id == id })).first {
            return shared.contains(w.dogID)
        }
        if let v = try? context.fetch(FetchDescriptor<Vaccine>(predicate: #Predicate { $0.id == id })).first {
            return shared.contains(v.dogID)
        }
        return true
    }

    /// Marks a dog as staying here on a sitter pass.
    func markVisiting(_ id: UUID, until: Date, from name: String) {
        guard let dog = try? context.fetch(FetchDescriptor<Dog>(predicate: #Predicate { $0.id == id })).first else { return }
        if dog.visitingUntil != until { dog.visitingUntil = until }
        if dog.visitingFrom != name { dog.visitingFrom = name }
    }

    /// A sitter pass ended: the visiting dog and everything about it leaves this iPhone.
    /// Walks the sitter's own dogs shared with it stay, just without the visitor.
    func removeVisitingDog(_ id: UUID) {
        let mine = Set(dogs().filter { !$0.isVisiting }.map(\.id))
        for a in (try? context.fetch(FetchDescriptor<Activity>())) ?? [] where a.dogIDs.contains(id) {
            let kept = a.dogIDs.filter { mine.contains($0) }
            if kept.isEmpty { context.delete(a) } else { a.dogIDs = kept }
        }
        for w in (try? context.fetch(FetchDescriptor<WeightEntry>())) ?? [] where w.dogID == id { context.delete(w) }
        for v in (try? context.fetch(FetchDescriptor<Vaccine>())) ?? [] where v.dogID == id { context.delete(v) }
        if let dog = try? context.fetch(FetchDescriptor<Dog>(predicate: #Predicate { $0.id == id })).first { context.delete(dog) }
        save(fromSync: true)
    }

    /// Dogs that came to this iPhone from others in that household.
    func sharedDogs(from household: UUID) -> [Dog] {
        let key = household.uuidString
        return dogs().filter { $0.sharedFrom == key }
    }

    /// Sharing stopped and the person chose Remove: the dogs that came from the household leave
    /// this iPhone, with their history. Walks shared with this iPhone's own dogs stay, without them.
    func removeSharedDogs(from household: UUID) {
        let leaving = Set(sharedDogs(from: household).map(\.id))
        guard !leaving.isEmpty else { return }
        for a in (try? context.fetch(FetchDescriptor<Activity>())) ?? [] where !leaving.isDisjoint(with: a.dogIDs) {
            let kept = a.dogIDs.filter { !leaving.contains($0) }
            if kept.isEmpty { context.delete(a) } else { a.dogIDs = kept }
        }
        for w in (try? context.fetch(FetchDescriptor<WeightEntry>())) ?? [] where leaving.contains(w.dogID) { context.delete(w) }
        for v in (try? context.fetch(FetchDescriptor<Vaccine>())) ?? [] where leaving.contains(v.dogID) { context.delete(v) }
        for dog in dogs() where leaving.contains(dog.id) { context.delete(dog) }
        save(fromSync: true)
    }

    /// Sharing stopped and the person chose Keep: the dogs become theirs like any other.
    func keepSharedDogs(from household: UUID) {
        for dog in sharedDogs(from: household) { dog.sharedFrom = "" }
        save(fromSync: true)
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
        let challenge = RewardEngine.challengeBadges(ChallengeHistory.results(for: dog.id), everyone: ChallengeHistory.all(),
                                                     birthday: dog.birthday)
        return fromActivity.merging(RewardEngine.profileBadges(profileFacts(for: dog))) { first, _ in first }
            .merging(challenge) { first, _ in first }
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

    func save(fromSync: Bool = false) {
        try? context.save()
        if !fromSync {
            HouseholdSync.shared.scheduleSync()
            PassSync.shared.scheduleSync()
        }
        PhoneSync.shared.pushSnapshot()
        Reminders.reschedule()
        LokiShortcuts.updateAppShortcutParameters()
        WidgetWriter.refresh()
    }

    func snapshot() -> WatchSnapshot {
        let all = records()
        var stats: [String: DogStats] = [:]
        let dogs = dogs()
        for dog in dogs {
            stats[dog.id.uuidString] = RewardEngine.stats(for: dog.id, goal: dog.goalMinutes, birthday: dog.birthday, records: all)
        }
        return WatchSnapshot(dogs: dogs.map(\.info), stats: stats,
                             metric: UserDefaults.standard.bool(forKey: Units.key),
                             chime: ChimeSettings.load(),
                             names: CustomNames.all,
                             theme: UserDefaults.standard.string(forKey: AppTheme.key),
                             watchOrder: WatchScreen.order().map(\.rawValue),
                             taglines: FunnyLines.saved)
    }
}
