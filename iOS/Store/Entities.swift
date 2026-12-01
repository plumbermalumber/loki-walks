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
