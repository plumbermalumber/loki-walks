import Foundation
import SwiftData

// iCloud sync rules: every property needs a default value and nothing can be marked unique.

@Model
final class Dog {
    var id: UUID = UUID()
    var name: String = ""
    var breed: String = ""
    var sizeRaw: String = "medium"
    var weightLb: Double = 40
    var color: String = ""
    var birthday: Date?
    var goalMinutes: Int = 60
    var createdAt: Date = Date()

    // Profile photo, stored outside the main database and synced through iCloud.
    @Attribute(.externalStorage) var photo: Data?
    var photoAddedAt: Date?
    var profileFilledAt: Date?

    // Health profile, shown on page 1 of the vet report. All optional free text.
    var sex: String = ""
    var neutered: Bool = false
    var microchip: String = ""
    var conditions: String = ""
    var allergies: String = ""
    var medications: String = ""
    var behavior: String = ""
    var diet: String = ""
    var vetName: String = ""
    var vetPhone: String = ""

    // Per-activity daily targets. 0 means no target. The overall goal is goalMinutes.
    var walkGoalMinutes: Int = 0
    var jogGoalMinutes: Int = 0
    var playGoalMinutes: Int = 0
    var peeGoal: Int = 0
    var poopGoal: Int = 0

    // Contacts, for the Today page's phone button and the care sheet.
    var emergencyVetName: String = ""
    var emergencyVetPhone: String = ""
    var backupName: String = ""
    var backupPhone: String = ""

    // Feeding plan, for the sitter: how many meals, how much, what, and when.
    var mealsPerDay: Int = 0
    var mealAmount: Double = 0
    var mealUnit: String = "cup"
    var foodName: String = ""
    /// Meal times as minutes after midnight, like "420,1080" for 7 AM and 6 PM.
    var mealTimes: String = ""

    /// Breeder mode: this dog's mom and dad (other dogs in the app), as comma separated ids. Empty for most dogs.
    var parentIDsRaw: String = ""

    var parentIDs: [UUID] {
        get { parentIDsRaw.split(separator: ",").compactMap { UUID(uuidString: String($0)) } }
        set { parentIDsRaw = newValue.map(\.uuidString).joined(separator: ",") }
    }

    /// "2 meals a day, 1 cup each, at 7:00 AM and 6:00 PM. Food: Pro Plan Lamb." Empty if not set.
    var feedingPlan: String {
        Feeding.plan(meals: mealsPerDay, amount: mealAmount, unit: mealUnit, food: foodName, times: mealTimes)
    }

    /// The feeding plan plus any extra diet notes, for the care sheet and vet report.
    var feedingSummary: String {
        [feedingPlan, diet.trimmingCharacters(in: .whitespacesAndNewlines)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// The minutes target for walk, jog or play, or 0 if none.
    func goal(for kind: ActivityKind) -> Int {
        switch kind {
        case .walk: return walkGoalMinutes
        case .jog: return jogGoalMinutes
        case .play: return playGoalMinutes
        default: return 0
        }
    }

    /// The daily count target for pee or poop, or 0 if none.
    func goal(for type: BathroomType) -> Int { type == .pee ? peeGoal : poopGoal }

    // Sitter pass: set on a sitter's iPhone while someone else's dog is staying with them.
    /// The next vet appointment, typed in or read off a vet paper. Shown on the Dogs card.
    var nextVetVisit: Date?
    var visitingUntil: Date?
    var visitingFrom: String = ""
    /// The household this dog came from (another person's dog shared with this iPhone), or "".
    /// Used only to offer removing it when sharing stops.
    var sharedFrom: String = ""
    /// Your own dog, shared with your household. Off until you switch it on (build 63).
    var shareWithHousehold: Bool = false

    /// Goes to the household: your dogs you chose to share, and dogs that came from it.
    var inHousehold: Bool { !isVisiting && (shareWithHousehold || !sharedFrom.isEmpty) }

    var isVisiting: Bool { visitingUntil != nil }

    /// The behavior profile (who they get along with, leash, recall, triggers...), as JSON.
    /// Added in build 58. See BehaviorProfile.
    var behaviorRaw: String = ""

    /// True once any part of the health profile has been filled in.
    var hasHealthProfile: Bool {
        ![conditions, allergies, medications, behavior, diet, microchip].allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
            || mealsPerDay > 0
    }

    init(name: String, breed: String = "", size: DogSize = .medium, weightLb: Double = 40, color: String = "", birthday: Date? = nil, goalMinutes: Int? = nil) {
        self.id = UUID()
        self.name = name
        self.breed = breed
        self.sizeRaw = size.rawValue
        self.weightLb = weightLb
        self.color = color
        self.birthday = birthday
        self.goalMinutes = goalMinutes ?? Goals.defaultGoal(size: size, birthday: birthday)
        self.createdAt = .now
    }

    var size: DogSize {
        get { DogSize(rawValue: sizeRaw) ?? .medium }
        set { sizeRaw = newValue.rawValue }
    }

    var info: DogInfo { DogInfo(id: id, name: name, goalMinutes: goalMinutes, birthday: birthday) }

    var advice: GoalAdvice { Goals.suggestion(size: size, birthday: birthday) }
}

/// One weigh-in. A new one is saved whenever a dog's weight changes.
@Model
final class WeightEntry {
    var id: UUID = UUID()
    var dogID: UUID = UUID()
    var date: Date = Date()
    var pounds: Double = 0

    init(dogID: UUID, pounds: Double, date: Date = .now) {
        self.id = UUID()
        self.dogID = dogID
        self.pounds = pounds
        self.date = date
    }
}

@Model
final class Activity {
    var id: UUID = UUID()
    var dogIDs: [UUID] = []
    var kindRaw: String = "walk"
    var start: Date = Date()
    var end: Date = Date()
    var activeSeconds: Double = 0
    var distanceMeters: Double = 0
    var bathroomRaw: String?
    var sourceRaw: String = "manual"
    var walker: String?
    /// Optional free-text note, like "tug of war" or "puzzle toy".
    var note: String?

    init(record: ActivityRecord) {
        self.id = record.id
        self.dogIDs = record.dogIDs
        self.kindRaw = record.kind.rawValue
        self.start = record.start
        self.end = record.end
        self.activeSeconds = record.activeSeconds
        self.distanceMeters = record.distanceMeters
        self.bathroomRaw = record.bathroom?.rawValue
        self.sourceRaw = record.source.rawValue
        self.walker = record.walker
        self.note = record.note
    }

    var kind: ActivityKind { ActivityKind(rawValue: kindRaw) ?? .walk }

    var record: ActivityRecord {
        ActivityRecord(
            id: id, dogIDs: dogIDs, kind: kind, start: start, end: end,
            activeSeconds: activeSeconds, distanceMeters: distanceMeters,
            bathroom: bathroomRaw.flatMap(BathroomType.init(rawValue:)),
            source: ActivitySource(rawValue: sourceRaw) ?? .manual,
            walker: walker,
            note: note)
    }
}

/// A vaccine record, with an optional due date for a reminder.
@Model
final class Vaccine {
    var id: UUID = UUID()
    var dogID: UUID = UUID()
    var name: String = ""
    var given: Date = Date()
    var due: Date?
    var note: String = ""

    init(dogID: UUID, name: String, given: Date, due: Date?, note: String = "") {
        self.id = UUID()
        self.dogID = dogID
        self.name = name
        self.given = given
        self.due = due
        self.note = note
    }

    var isOverdue: Bool { (due ?? .distantFuture) < Date() }
}

/// A vet visit or document: a title, a date, notes, and an optional photo of the paper.
/// Stays on this iPhone and in the person's own iCloud. Not shared with the household.
@Model
final class VetRecord {
    var id: UUID = UUID()
    var dogID: UUID = UUID()
    var date: Date = Date()
    var title: String = ""
    var notes: String = ""
    @Attribute(.externalStorage) var image: Data?
    /// True when the notes were pulled from the photo by the on-device AI.
    var readByAI: Bool = false
    var createdAt: Date = Date()

    init(dogID: UUID, date: Date, title: String, notes: String, image: Data?, readByAI: Bool = false) {
        self.id = UUID()
        self.dogID = dogID
        self.date = date
        self.title = title
        self.notes = notes
        self.image = image
        self.readByAI = readByAI
        self.createdAt = .now
    }
}


/// Turns a feeding plan into plain words for the sitter.
enum Feeding {
    static let units = ["cup", "scoop", "can", "g"]

    static func amountText(_ amount: Double, unit: String) -> String {
        guard amount > 0 else { return "" }
        if unit == "g" { return "\(Int(amount)) g" }
        let whole = Int(amount)
        let fraction: String
        switch amount - Double(whole) {
        case 0.2..<0.3: fraction = "¼"
        case 0.3..<0.4: fraction = "⅓"
        case 0.4..<0.6: fraction = "½"
        case 0.6..<0.7: fraction = "⅔"
        case 0.7..<0.8: fraction = "¾"
        default: fraction = ""
        }
        let number = whole == 0 ? fraction : "\(whole)\(fraction)"
        let plural = amount > 1 ? (unit == "g" ? "g" : unit + "s") : unit
        return "\(number) \(plural)"
    }

    static func times(_ raw: String) -> [Int] {
        raw.split(separator: ",").compactMap { Int($0) }
    }

    static func timeText(_ minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func plan(meals: Int, amount: Double, unit: String, food: String, times raw: String) -> String {
        guard meals > 0 else { return food.isEmpty ? "" : "Food: \(food)." }
        var text = meals == 1 ? "1 meal a day" : "\(meals) meals a day"
        let each = amountText(amount, unit: unit)
        if !each.isEmpty { text += ", \(each) each" }
        let list = times(raw).prefix(meals).map(timeText)
        if !list.isEmpty {
            text += ", at " + (list.count == 1 ? list[0] : list.dropLast().joined(separator: ", ") + " and " + list.last!)
        }
        text += "."
        if !food.isEmpty { text += " Food: \(food)." }
        return text
    }
}


/// One mood check: how a dog seemed at a moment, with an optional note.
@Model
final class MoodEntry {
    var id: UUID = UUID()
    var dogID: UUID = UUID()
    var date: Date = Date()
    var moodRaw: String = DogMood.calm.rawValue
    var note: String = ""

    var mood: DogMood {
        get { DogMood(rawValue: moodRaw) ?? .calm }
        set { moodRaw = newValue.rawValue }
    }

    init(dogID: UUID, mood: DogMood, date: Date = .now, note: String = "") {
        self.id = UUID()
        self.dogID = dogID
        self.date = date
        self.moodRaw = mood.rawValue
        self.note = note
    }
}
