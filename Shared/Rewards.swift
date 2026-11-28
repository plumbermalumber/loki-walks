import Foundation

/// Badges are only ever based on things LOKI actually measures.
enum Badge: String, Codable, CaseIterable, Identifiable {
    case firstMile, streak5, earlyBird, fetchMarathon, nightPatrol, hundredMiles

    var id: String { rawValue }

    var title: String {
        switch self {
        case .firstMile: return "First Mile Club"
        case .streak5: return "5 Day Streak"
        case .earlyBird: return "Early Bird"
        case .fetchMarathon: return "Fetch Marathon"
        case .nightPatrol: return "Night Patrol"
        case .hundredMiles: return "100 Mile Club"
        }
    }

    var line: String {
        switch self {
        case .firstMile: return "One mile down. Zero complaints filed."
        case .streak5: return "Consistency is a treat. Literally, give one."
        case .earlyBird: return "Out before 7 AM. The squirrels never saw it coming."
        case .fetchMarathon: return "30 minutes of play. Your arm: tired. The dog: unbothered."
        case .nightPatrol: return "A walk after 9 PM. The neighborhood is secure."
        case .hundredMiles: return "100 miles. That is a lot of sniffing."
        }
    }

    var howToEarn: String {
        switch self {
        case .firstMile: return "Walk or jog 1 mile in total."
        case .streak5: return "Hit the daily goal 5 days in a row."
        case .earlyBird: return "Start a walk or jog before 7 AM."
        case .fetchMarathon: return "Play for 30 minutes in one session."
        case .nightPatrol: return "Start a walk or jog after 9 PM. Reflective collar recommended."
        case .hundredMiles: return "Walk or jog 100 miles in total."
        }
    }

    var symbol: String {
        switch self {
        case .firstMile: return "flag.fill"
        case .streak5: return "flame.fill"
        case .earlyBird: return "sunrise.fill"
        case .fetchMarathon: return "tennisball.fill"
        case .nightPatrol: return "moon.stars.fill"
        case .hundredMiles: return "mountain.2.fill"
        }
    }
}

enum RewardEngine {
    static let metersPerMile = 1609.344

    static func minutes(on day: Date, in records: [ActivityRecord], calendar: Calendar = .current) -> Int {
        let seconds = records
            .filter { $0.kind.isTimed && calendar.isDate($0.start, inSameDayAs: day) }
            .reduce(0.0) { $0 + $1.activeSeconds }
        return Int((seconds / 60).rounded())
    }

    static func goalMet(on day: Date, in records: [ActivityRecord], goal: Int, calendar: Calendar = .current) -> Bool {
        minutes(on: day, in: records, calendar: calendar) >= goal
    }

    /// Days in a row the goal was met, counting back from `day`.
    static func streak(endingOn day: Date, in records: [ActivityRecord], goal: Int, calendar: Calendar = .current) -> Int {
        var count = 0
        var cursor = day
        while count < 3650, goalMet(on: cursor, in: records, goal: goal, calendar: calendar) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }

    /// The current streak: today counts if the goal is already met, otherwise it runs through yesterday.
    static func currentStreak(in records: [ActivityRecord], goal: Int, now: Date = .now, calendar: Calendar = .current) -> Int {
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let before = streak(endingOn: yesterday, in: records, goal: goal, calendar: calendar)
        return goalMet(on: now, in: records, goal: goal, calendar: calendar) ? before + 1 : before
    }

    /// Every badge earned so far, with the date it was earned.
    static func earned(in records: [ActivityRecord], goal: Int, now: Date = .now, calendar: Calendar = .current) -> [Badge: Date] {
        var result: [Badge: Date] = [:]
        let sorted = records.sorted { $0.start < $1.start }
        var miles = 0.0

        for record in sorted {
            miles += record.miles
            let hour = calendar.component(.hour, from: record.start)
            if miles >= 1, result[.firstMile] == nil { result[.firstMile] = record.end }
            if miles >= 100, result[.hundredMiles] == nil { result[.hundredMiles] = record.end }
            if record.kind.tracksDistance, hour < 7, result[.earlyBird] == nil { result[.earlyBird] = record.end }
            if record.kind.tracksDistance, hour >= 21, result[.nightPatrol] == nil { result[.nightPatrol] = record.end }
            if record.kind == .play, record.activeSeconds >= 1800, result[.fetchMarathon] == nil { result[.fetchMarathon] = record.end }
        }

        if let first = sorted.first {
            var day = calendar.startOfDay(for: first.start)
            let last = calendar.startOfDay(for: now)
            var run = 0
            while day <= last {
                if goalMet(on: day, in: sorted, goal: goal, calendar: calendar) {
                    run += 1
                    if run >= 5 { result[.streak5] = day; break }
                } else {
                    run = 0
                }
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }
        return result
    }

    /// Badges a single new session unlocks, judged from the watch's summary numbers.
    static func newBadges(for record: ActivityRecord, stats: DogStats, calendar: Calendar = .current) -> [Badge] {
        let already = Set(stats.earned)
        let hour = calendar.component(.hour, from: record.start)
        var found: [Badge] = []

        func check(_ badge: Badge, _ condition: Bool) {
            if condition, !already.contains(badge) { found.append(badge) }
        }

        check(.firstMile, stats.totalMiles < 1 && stats.totalMiles + record.miles >= 1)
        check(.hundredMiles, stats.totalMiles < 100 && stats.totalMiles + record.miles >= 100)
        check(.earlyBird, record.kind.tracksDistance && hour < 7)
        check(.nightPatrol, record.kind.tracksDistance && hour >= 21)
        check(.fetchMarathon, record.kind == .play && record.activeSeconds >= 1800)
        let before = stats.todayMinutes
        let after = before + record.minutes
        check(.streak5, record.kind.isTimed && before < stats.goalMinutes && after >= stats.goalMinutes && stats.streakBeforeToday + 1 >= 5)
        return found
    }

    /// Builds the summary numbers for one dog.
    static func stats(for dogID: UUID, goal: Int, records all: [ActivityRecord], now: Date = .now, calendar: Calendar = .current) -> DogStats {
        let records = all.filter { $0.dogIDs.contains(dogID) }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        return DogStats(
            asOf: now,
            todayMinutes: minutes(on: now, in: records, calendar: calendar),
            goalMinutes: goal,
            streakBeforeToday: streak(endingOn: yesterday, in: records, goal: goal, calendar: calendar),
            totalMiles: records.reduce(0) { $0 + $1.miles },
            earned: Array(earned(in: records, goal: goal, now: now, calendar: calendar).keys)
        )
    }
}
