import Foundation
import SwiftData

@Model
final class Dog {
    @Attribute(.unique) var id: UUID
    var name: String
    var breed: String
    var sizeRaw: String
    var weightLb: Double
    var color: String
    var birthday: Date?
    var goalMinutes: Int
    var createdAt: Date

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

    var info: DogInfo { DogInfo(id: id, name: name, goalMinutes: goalMinutes) }

    var advice: GoalAdvice { Goals.suggestion(size: size, birthday: birthday) }
}

/// One weigh-in. A new one is saved whenever a dog's weight changes.
@Model
final class WeightEntry {
    @Attribute(.unique) var id: UUID
    var dogID: UUID
    var date: Date
    var pounds: Double

    init(dogID: UUID, pounds: Double, date: Date = .now) {
        self.id = UUID()
        self.dogID = dogID
        self.pounds = pounds
        self.date = date
    }
}

@Model
final class Activity {
    @Attribute(.unique) var id: UUID
    var dogIDs: [UUID]
    var kindRaw: String
    var start: Date
    var end: Date
    var activeSeconds: Double
    var distanceMeters: Double
    var bathroomRaw: String?
    var sourceRaw: String
    var walker: String?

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
    }

    var kind: ActivityKind { ActivityKind(rawValue: kindRaw) ?? .walk }

    var record: ActivityRecord {
        ActivityRecord(
            id: id, dogIDs: dogIDs, kind: kind, start: start, end: end,
            activeSeconds: activeSeconds, distanceMeters: distanceMeters,
            bathroom: bathroomRaw.flatMap(BathroomType.init(rawValue:)),
            source: ActivitySource(rawValue: sourceRaw) ?? .manual,
            walker: walker)
    }
}
