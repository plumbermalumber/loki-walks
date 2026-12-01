import Foundation

/// Badges are only ever based on things LOKI actually measures,
/// and none of them reward overdoing it. Each day's goal counts once.
enum Badge: String, Codable, CaseIterable, Identifiable {
    // Getting started
    case firstSteps, zoomies, numberTwo
    // Distance
    case firstMile, tenMiles, fiftyMiles, hundredMiles
    // Streaks
    case streak3, streak5, streak7, streak30
    // Time of day and calendar
    case earlyBird, lunchBreak, goldenHour, nightPatrol, weekendWarrior, newLeash
    // Sessions
    case scenicRoute, doubleFeature, packLeader, fetchMarathon, proFetcher, centurion
    // Bathroom
    case multitasker, scoopTroop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .firstSteps: return "Leash Day One"
        case .zoomies: return "Zoomies Unlocked"
        case .numberTwo: return "Number Two, Logged"
        case .firstMile: return "First Mile Club"
        case .tenMiles: return "Ten Mile Tail"
        case .fiftyMiles: return "Half-Century Sniffer"
        case .hundredMiles: return "100 Mile Club"
        case .streak3: return "Three-Peat"
        case .streak5: return "5 Day Streak"
        case .streak7: return "Week of Woofs"
        case .streak30: return "Creature of Habit"
        case .earlyBird: return "Early Bird"
        case .lunchBreak: return "Lunch Break Legend"
        case .goldenHour: return "Golden Hour"
        case .nightPatrol: return "Night Patrol"
        case .weekendWarrior: return "Weekend Warrior"
        case .newLeash: return "New Leash on Life"
        case .scenicRoute: return "The Scenic Route"
        case .doubleFeature: return "Double Feature"
        case .packLeader: return "Pack Leader"
        case .fetchMarathon: return "Fetch Marathon"
        case .proFetcher: return "Professional Fetcher"
        case .centurion: return "Century of Strolls"
        case .multitasker: return "Multitasker"
        case .scoopTroop: return "The Scoop Troop"
        }
    }

    /// The witty line shown when it's earned.
    var line: String {
        switch self {
        case .firstSteps: return "The first of many sniffs. Officially a LOKI dog."
        case .zoomies: return "First jog. The leash has never moved this fast."
        case .numberTwo: return "First poop logged. A proud, if slightly odd, milestone."
        case .firstMile: return "One mile down. Zero complaints filed."
        case .tenMiles: return "Ten miles. That's a lot of wags per mile."
        case .fiftyMiles: return "Fifty miles of smelling everything twice."
        case .hundredMiles: return "100 miles. Every fire hydrant in town knows your name."
        case .streak3: return "Three days in a row. A pattern is forming."
        case .streak5: return "Consistency is a treat. Literally, give one."
        case .streak7: return "A whole week. The leash knows the drill now."
        case .streak30: return "30 days straight. You're basically a sundial with a dog."
        case .earlyBird: return "Out before 7 AM. The squirrels never saw it coming."
        case .lunchBreak: return "A midday walk. Emails can wait. Squirrels can't."
        case .goldenHour: return "A sunset stroll. Very cinematic. Very sniffy."
        case .nightPatrol: return "A walk after 9 PM. The neighborhood is secure."
        case .weekendWarrior: return "Saturday and Sunday walks. Weekends are for the dogs."
        case .newLeash: return "A New Year's Day walk. Resolution: more sniffs."
        case .scenicRoute: return "An hour-long walk. Every bush has been thoroughly reviewed."
        case .doubleFeature: return "Two walks in one day. The sequel was even better."
        case .packLeader: return "Walking more than one dog. Leash juggling: expert."
        case .fetchMarathon: return "30 minutes of play. Your arm: tired. The dog: unbothered."
        case .proFetcher: return "25 play sessions. The ball has asked for a vacation."
        case .centurion: return "100 walks. Your shoes would like a word."
        case .multitasker: return "Logged a poop mid-walk without missing a step."
        case .scoopTroop: return "100 bathroom breaks logged. You are the scoop."
        }
    }

    var howToEarn: String {
        switch self {
        case .firstSteps: return "Track your first walk, jog or play session."
        case .zoomies: return "Go for your first jog."
        case .numberTwo: return "Log your first poop."
        case .firstMile: return "Walk or jog 1 mile in total."
        case .tenMiles: return "Walk or jog 10 miles in total."
        case .fiftyMiles: return "Walk or jog 50 miles in total."
        case .hundredMiles: return "Walk or jog 100 miles in total."
        case .streak3: return "Hit the daily goal 3 days in a row."
        case .streak5: return "Hit the daily goal 5 days in a row."
        case .streak7: return "Hit the daily goal 7 days in a row."
        case .streak30: return "Hit the daily goal 30 days in a row."
        case .earlyBird: return "Start a walk or jog before 7 AM."
        case .lunchBreak: return "Start a walk between 11:30 AM and 1:30 PM."
        case .goldenHour: return "Start a walk or jog between 5 and 7 PM."
        case .nightPatrol: return "Start a walk or jog after 9 PM. Reflective collar recommended."
        case .weekendWarrior: return "Walk on both Saturday and Sunday of the same weekend."
        case .newLeash: return "Walk or jog on January 1."
        case .scenicRoute: return "Take a walk of 60 minutes or more."
        case .doubleFeature: return "Take two walks in one day."
        case .packLeader: return "Track a session with two or more dogs."
        case .fetchMarathon: return "Play for 30 minutes in one session."
        case .proFetcher: return "Log 25 play sessions."
        case .centurion: return "Take 100 walks."
        case .multitasker: return "Log a poop during a walk or jog."
        case .scoopTroop: return "Log 100 bathroom breaks."
        }
    }

    var symbol: String {
        switch self {
        case .firstSteps: return "pawprint.fill"
        case .zoomies: return "hare.fill"
        case .numberTwo: return "checkmark.seal.fill"
        case .firstMile: return "flag.fill"
        case .tenMiles: return "map.fill"
        case .fiftyMiles: return "binoculars.fill"
        case .hundredMiles: return "mountain.2.fill"
        case .streak3: return "3.circle.fill"
        case .streak5: return "flame.fill"
        case .streak7: return "calendar"
        case .streak30: return "sun.max.fill"
        case .earlyBird: return "sunrise.fill"
        case .lunchBreak: return "fork.knife"
        case .goldenHour: return "sunset.fill"
        case .nightPatrol: return "moon.stars.fill"
        case .weekendWarrior: return "sparkles"
        case .newLeash: return "party.popper.fill"
        case .scenicRoute: return "leaf.fill"
        case .doubleFeature: return "film.fill"
        case .packLeader: return "pawprint.circle.fill"
        case .fetchMarathon: return "tennisball.fill"
        case .proFetcher: return "trophy.fill"
        case .centurion: return "shoeprints.fill"
        case .multitasker: return "wand.and.stars"
        case .scoopTroop: return "bag.fill"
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

    private static func minuteOfDay(_ date: Date, _ calendar: Calendar) -> Int {
        calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }

    /// Badges a single record earns by itself, whatever came before it.
    private static func momentBadges(_ r: ActivityRecord, calendar: Calendar) -> [Badge] {
        var found: [Badge] = []
        let minute = minuteOfDay(r.start, calendar)
        if r.kind.isTimed { found.append(.firstSteps) }
        if r.kind == .jog { found.append(.zoomies) }
        if r.kind == .bathroom, r.bathroom == .poop { found.append(.numberTwo) }
        if r.kind.tracksDistance {
            if minute < 7 * 60 { found.append(.earlyBird) }
            if minute >= 17 * 60, minute < 19 * 60 { found.append(.goldenHour) }
            if minute >= 21 * 60 { found.append(.nightPatrol) }
            let parts = calendar.dateComponents([.month, .day], from: r.start)
            if parts.month == 1, parts.day == 1 { found.append(.newLeash) }
        }
        if r.kind == .walk {
            if minute >= 11 * 60 + 30, minute < 13 * 60 + 30 { found.append(.lunchBreak) }
            if r.activeSeconds >= 3600 { found.append(.scenicRoute) }
        }
        if r.kind == .play, r.activeSeconds >= 1800 { found.append(.fetchMarathon) }
        if r.kind.isTimed, r.dogIDs.count >= 2 { found.append(.packLeader) }
        return found
    }

    /// Every badge earned so far by one dog's records, with the date it was earned.
    static func earned(in records: [ActivityRecord], goal: Int, now: Date = .now, calendar: Calendar = .current) -> [Badge: Date] {
        var result: [Badge: Date] = [:]
        func give(_ badge: Badge, _ date: Date) { if result[badge] == nil { result[badge] = date } }

        let sorted = records.sorted { $0.start < $1.start }
        let timed = sorted.filter { $0.kind.tracksDistance }
        var miles = 0.0
        var walks = 0, plays = 0, bathrooms = 0
        var walkDays: [Date: Int] = [:]

        for r in sorted {
            for badge in momentBadges(r, calendar: calendar) { give(badge, r.end) }
            miles += r.miles
            if miles >= 1 { give(.firstMile, r.end) }
            if miles >= 10 { give(.tenMiles, r.end) }
            if miles >= 50 { give(.fiftyMiles, r.end) }
            if miles >= 100 { give(.hundredMiles, r.end) }
            switch r.kind {
            case .walk:
                walks += 1
                if walks >= 100 { give(.centurion, r.end) }
                let day = calendar.startOfDay(for: r.start)
                walkDays[day, default: 0] += 1
                if walkDays[day, default: 0] >= 2 { give(.doubleFeature, r.end) }
                if calendar.component(.weekday, from: r.start) == 1,
                   let saturday = calendar.date(byAdding: .day, value: -1, to: day), walkDays[saturday] != nil {
                    give(.weekendWarrior, r.end)
                }
            case .play:
                plays += 1
                if plays >= 25 { give(.proFetcher, r.end) }
            case .bathroom:
                bathrooms += 1
                if bathrooms >= 100 { give(.scoopTroop, r.end) }
                if r.bathroom == .poop, timed.contains(where: { $0.start <= r.start && r.start <= $0.end }) {
                    give(.multitasker, r.end)
                }
            case .jog:
                break
            }
        }

        // Streaks, walking forward one day at a time.
        if let first = sorted.first {
            var day = calendar.startOfDay(for: first.start)
            let last = calendar.startOfDay(for: now)
            var run = 0
            while day <= last {
                if goalMet(on: day, in: sorted, goal: goal, calendar: calendar) {
                    run += 1
                    if run >= 3 { give(.streak3, day) }
                    if run >= 5 { give(.streak5, day) }
                    if run >= 7 { give(.streak7, day) }
                    if run >= 30 { give(.streak30, day) }
                } else {
                    run = 0
                }
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }
        return result
    }

    /// Badges a single new record unlocks, judged from the watch's summary numbers.
    /// `duringWalk` is true when a bathroom break is logged in the middle of a walk or jog.
    static func newBadges(for record: ActivityRecord, stats: DogStats, duringWalk: Bool = false,
                          calendar: Calendar = .current) -> [Badge] {
        let already = Set(stats.earned)
        var found: [Badge] = []
        func check(_ badge: Badge, _ condition: Bool) {
            if condition, !already.contains(badge), !found.contains(badge) { found.append(badge) }
        }

        for badge in momentBadges(record, calendar: calendar) { check(badge, true) }

        let before = stats.totalMiles, after = stats.totalMiles + record.miles
        let marks: [(Badge, Double)] = [(.firstMile, 1), (.tenMiles, 10), (.fiftyMiles, 50), (.hundredMiles, 100)]
        for (badge, mark) in marks {
            check(badge, before < mark && after >= mark)
        }

        switch record.kind {
        case .walk:
            check(.centurion, (stats.walkCount ?? 0) + 1 >= 100)
            check(.doubleFeature, (stats.todayWalks ?? 0) >= 1)
            check(.weekendWarrior, calendar.component(.weekday, from: record.start) == 1 && stats.walkedYesterday == true)
        case .play:
            check(.proFetcher, (stats.playCount ?? 0) + 1 >= 25)
        case .bathroom:
            check(.scoopTroop, (stats.bathroomCount ?? 0) + 1 >= 100)
            check(.multitasker, duringWalk && record.bathroom == .poop)
        case .jog:
            break
        }

        if record.kind.isTimed, stats.todayMinutes < stats.goalMinutes,
           stats.todayMinutes + record.minutes >= stats.goalMinutes {
            let streak = stats.streakBeforeToday + 1
            check(.streak3, streak >= 3)
            check(.streak5, streak >= 5)
            check(.streak7, streak >= 7)
            check(.streak30, streak >= 30)
        }
        return found
    }

    /// Builds the summary numbers for one dog.
    static func stats(for dogID: UUID, goal: Int, records all: [ActivityRecord], now: Date = .now, calendar: Calendar = .current) -> DogStats {
        let records = all.filter { $0.dogIDs.contains(dogID) }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let walks = records.filter { $0.kind == .walk }
        return DogStats(
            asOf: now,
            todayMinutes: minutes(on: now, in: records, calendar: calendar),
            goalMinutes: goal,
            streakBeforeToday: streak(endingOn: yesterday, in: records, goal: goal, calendar: calendar),
            totalMiles: records.reduce(0) { $0 + $1.miles },
            earned: Array(earned(in: records, goal: goal, now: now, calendar: calendar).keys),
            walkCount: walks.count,
            jogCount: records.filter { $0.kind == .jog }.count,
            playCount: records.filter { $0.kind == .play }.count,
            bathroomCount: records.filter { $0.kind == .bathroom }.count,
            todayWalks: walks.filter { calendar.isDate($0.start, inSameDayAs: now) }.count,
            walkedYesterday: walks.contains { calendar.isDate($0.start, inSameDayAs: yesterday) }
        )
    }
}
