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

    var hasContacts: Bool {
        ![vetPhone, emergencyVetPhone, backupPhone].allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    // Sitter pass: set on a sitter's iPhone while someone else's dog is staying with them.
    var visitingUntil: Date?
    var visitingFrom: String = ""

    var isVisiting: Bool { visitingUntil != nil }

    /// True once any part of the health profile has been filled in.
    var hasHealthProfile: Bool {
        ![conditions, allergies, medications, behavior, diet, microchip].allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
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
