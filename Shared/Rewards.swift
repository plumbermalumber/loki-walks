import Foundation

/// Badges are only ever based on things LOKI actually measures,
/// and none of them reward overdoing it. Each day's goal counts once.
enum Badge: String, Codable, CaseIterable, Identifiable {
    // Getting started
    case firstSteps, zoomies, gameOn, numberTwo
    // Distance
    case firstMile, tenMiles, fiftyMiles, hundredMiles
    // Goal streaks
    case streak3, streak5, streak7, streak30, streak100, streak365, perfectWeek, perfectMonth
    // Logging habits
    case pupparazzi, dearDiary, clockwork
    // Time of day
    case earlyBird, lunchBreak, goldenHour, nightPatrol
    // Sessions
    case scenicRoute, doubleFeature, weekendWarrior, varietyPack, packLeader, fetchMarathon, proFetcher, centurion
    // Bathroom
    case multitasker, hydrantHistorian, scoopTroop
    // Health profile (iPhone only)
    case sayCheese, openBook, weighToGo, scaleModel, shotCaller, boosterClub
    // Special days
    case birthday, newLeash, puppyLove, petDay, earthDay, dogDay, halloween, thanksgiving, christmas
    // Daily challenge (titles and lines live in ChallengeRewards.swift)
    case quiz1, quiz3, quiz7, quiz14, quiz30, quiz50, quiz100, quiz200, quiz365
    case quizRun3, quizRun7, quizRun14, quizRun30, quizRun60, quizRun100, quizRun365
    case perfect1, perfect5, perfect10, perfect25, perfect50, perfect100, perfectRun3, perfectRun7
    case exact10, exact50, exact100, exact250, exact500, close10, close50, close100
    case knowPoop, knowPee, knowWalks, knowLongest, knowDistance, knowVaccine, knowVet, knowWeight, knowMood, knowBirthday
    case masterPoop, masterPee, masterWalks, masterWeight, masterMood
    case knowItAll, comeback, quizEarly, quizLate, quizWeekend, horseshoes, packProfessor, quizBirthday, quizMonth

    var id: String { rawValue }

    /// Limited to one day a year, like Apple's limited edition awards.
    var isSpecialDay: Bool {
        switch self {
        case .birthday, .newLeash, .puppyLove, .petDay, .earthDay, .dogDay, .halloween, .thanksgiving, .christmas: return true
        default: return false
        }
    }

    var title: String {
        switch self {
        case .streak100: return "Triple Digits"
        case .streak365: return "Year of the Dog"
        case .sayCheese: return "Say Cheese"
        case .openBook: return "Open Book"
        case .weighToGo: return "Weigh to Go"
        case .scaleModel: return "Scale Model"
        case .shotCaller: return "Shot Caller"
        case .boosterClub: return "Booster Club"
        case .firstSteps: return "Leash Day One"
        case .zoomies: return "Zoomies Unlocked"
        case .gameOn: return "Game On"
        case .numberTwo: return "Number Two, Logged"
        case .firstMile: return "First Mile Club"
        case .tenMiles: return "Ten Mile Tail"
        case .fiftyMiles: return "Half-Century Sniffer"
        case .hundredMiles: return "100 Mile Club"
        case .streak3: return "Three-Peat"
        case .streak5: return "5 Day Streak"
        case .streak7: return "Week of Woofs"
        case .streak30: return "Creature of Habit"
        case .perfectWeek: return "Perfect Week"
        case .perfectMonth: return "Perfect Month"
        case .pupparazzi: return "Pupparazzi"
        case .dearDiary: return "Dear Dog Diary"
        case .clockwork: return "Regular as Clockwork"
        case .earlyBird: return "Early Bird"
        case .lunchBreak: return "Lunch Break Legend"
        case .goldenHour: return "Golden Hour"
        case .nightPatrol: return "Night Patrol"
        case .scenicRoute: return "The Scenic Route"
        case .doubleFeature: return "Double Feature"
        case .weekendWarrior: return "Weekend Warrior"
        case .varietyPack: return "Variety Pack"
        case .packLeader: return "Pack Leader"
        case .fetchMarathon: return "Fetch Marathon"
        case .proFetcher: return "Professional Fetcher"
        case .centurion: return "Century of Strolls"
        case .multitasker: return "Multitasker"
        case .hydrantHistorian: return "Hydrant Historian"
        case .scoopTroop: return "The Scoop Troop"
        case .birthday: return "Birthday Zoomies"
        case .newLeash: return "New Leash on Life"
        case .puppyLove: return "Puppy Love"
        case .petDay: return "Pet Day Parade"
        case .earthDay: return "Earth Day Explorer"
        case .dogDay: return "National Dog Day"
        case .halloween: return "Boo-tiful Walk"
        case .thanksgiving: return "Gobble Gobble Stroll"
        case .christmas: return "Jingle Paws"
        default: return Badge.challengeInfo[self]?.title ?? rawValue
        }
    }

    /// The witty line shown when it's earned.
    var line: String {
        switch self {
        case .streak100: return "100 days in a row. That's not a streak, that's a lifestyle."
        case .streak365: return "A whole year, every single day. Legendary. Frame it. Then go for a walk."
        case .sayCheese: return "Profile photo added. Unreasonably photogenic."
        case .openBook: return "Health profile filled in. Your vet will be thrilled."
        case .weighToGo: return "First weigh-in logged. Numbers don't lie, but they do wag."
        case .scaleModel: return "Weighed in four different months. Very on top of things."
        case .shotCaller: return "First vaccine on record. Paperwork, but make it cute."
        case .boosterClub: return "Every vaccine with a due date is up to date. Gold star."
        case .firstSteps: return "The first of many sniffs. Officially a LOKI dog."
        case .zoomies: return "First jog. The leash has never moved this fast."
        case .gameOn: return "First play session. Fun has been officially logged."
        case .numberTwo: return "First poop logged. A proud, if slightly odd, milestone."
        case .firstMile: return "One mile down. Zero complaints filed."
        case .tenMiles: return "Ten miles. That's a lot of wags per mile."
        case .fiftyMiles: return "Fifty miles of smelling everything twice."
        case .hundredMiles: return "100 miles. Every fire hydrant in town knows your name."
        case .streak3: return "Three days in a row. A pattern is forming."
        case .streak5: return "Consistency is a treat. Literally, give one."
        case .streak7: return "Seven days straight. The leash knows the drill now."
        case .streak30: return "30 days straight. You're basically a sundial with a dog."
        case .perfectWeek: return "Goal hit every day, Monday to Sunday. Chef's kiss. Dog's lick."
        case .perfectMonth: return "Every single day of the month. Somebody frame this."
        case .pupparazzi: return "Something logged 7 days in a row. Every moment, documented."
        case .dearDiary: return "30 days of logging. This dog has a better journal than you."
        case .clockwork: return "A poop logged 7 days running. Very regular. Very proud."
        case .earlyBird: return "Out before 7 AM. The squirrels never saw it coming."
        case .lunchBreak: return "A midday walk. Emails can wait. Squirrels can't."
        case .goldenHour: return "A sunset stroll. Very cinematic. Very sniffy."
        case .nightPatrol: return "A walk after 9 PM. The neighborhood is secure."
        case .scenicRoute: return "An hour-long walk. Every bush has been thoroughly reviewed."
        case .doubleFeature: return "Two walks in one day. The sequel was even better."
        case .weekendWarrior: return "Saturday and Sunday walks. Weekends are for the dogs."
        case .varietyPack: return "A walk, a jog and a play session in one week. Range!"
        case .packLeader: return "More than one dog at once. Leash juggling: expert."
        case .fetchMarathon: return "30 minutes of play. Your arm: tired. The dog: unbothered."
        case .proFetcher: return "25 play sessions. The ball has asked for a vacation."
        case .centurion: return "100 walks. Your shoes would like a word."
        case .multitasker: return "Logged a poop mid-walk without missing a step."
        case .hydrantHistorian: return "50 pees logged. Every tree has been notified."
        case .scoopTroop: return "100 bathroom breaks logged. You are the scoop."
        case .birthday: return "Out on their birthday. Another trip around the sun, with extra sniffs."
        case .newLeash: return "A New Year's Day walk. Resolution: more sniffs."
        case .puppyLove: return "A Valentine's Day outing. Best date ever, honestly."
        case .petDay: return "Out and about on National Pet Day. A celebrity sighting."
        case .earthDay: return "An Earth Day walk. Leave only paw prints."
        case .dogDay: return "Out on National Dog Day. Their holiday, their rules."
        case .halloween: return "A Halloween walk. Spooky season, sniffy reason."
        case .thanksgiving: return "A Thanksgiving stroll. Thankful for walks (and dropped turkey)."
        case .christmas: return "A Christmas Day outing. Best present: you, a leash, and time."
        default: return Badge.challengeInfo[self]?.line ?? ""
        }
    }

    var howToEarn: String {
        switch self {
        case .streak100: return "Hit the daily goal 100 days in a row."
        case .streak365: return "Hit the daily goal 365 days in a row."
        case .sayCheese: return "Add a profile photo for your dog."
        case .openBook: return "Fill in part of the health profile (conditions, allergies, behavior...)."
        case .weighToGo: return "Log a weight for your dog."
        case .scaleModel: return "Log a weigh-in in four different months."
        case .shotCaller: return "Add a vaccine record."
        case .boosterClub: return "Have every vaccine with a due date be up to date."
        case .firstSteps: return "Track your first walk, jog or play session."
        case .zoomies: return "Go for your first jog."
        case .gameOn: return "Log your first play session."
        case .numberTwo: return "Log your first poop."
        case .firstMile: return "Walk or jog 1 mile in total."
        case .tenMiles: return "Walk or jog 10 miles in total."
        case .fiftyMiles: return "Walk or jog 50 miles in total."
        case .hundredMiles: return "Walk or jog 100 miles in total."
        case .streak3: return "Hit the daily goal 3 days in a row."
        case .streak5: return "Hit the daily goal 5 days in a row."
        case .streak7: return "Hit the daily goal 7 days in a row."
        case .streak30: return "Hit the daily goal 30 days in a row."
        case .perfectWeek: return "Hit the daily goal every day from Monday to Sunday."
        case .perfectMonth: return "Hit the daily goal every day of a calendar month."
        case .pupparazzi: return "Log anything 7 days in a row."
        case .dearDiary: return "Log anything 30 days in a row."
        case .clockwork: return "Log a poop 7 days in a row."
        case .earlyBird: return "Start a walk or jog before 7 AM."
        case .lunchBreak: return "Start a walk between 11:30 AM and 1:30 PM."
        case .goldenHour: return "Start a walk or jog between 5 and 7 PM."
        case .nightPatrol: return "Start a walk or jog after 9 PM. Reflective collar recommended."
        case .scenicRoute: return "Take a walk of 60 minutes or more."
        case .doubleFeature: return "Take two walks in one day."
        case .weekendWarrior: return "Walk on both Saturday and Sunday of the same weekend."
        case .varietyPack: return "Walk, jog and play in the same week (Monday to Sunday)."
        case .packLeader: return "Track a session with two or more dogs."
        case .fetchMarathon: return "Play for 30 minutes in one session."
        case .proFetcher: return "Log 25 play sessions."
        case .centurion: return "Take 100 walks."
        case .multitasker: return "Log a poop during a walk or jog."
        case .hydrantHistorian: return "Log 50 pees."
        case .scoopTroop: return "Log 100 bathroom breaks."
        case .birthday: return "Walk, jog or play on your dog's birthday. Add it in their profile."
        case .newLeash: return "Walk, jog or play on January 1."
        case .puppyLove: return "Walk, jog or play on February 14."
        case .petDay: return "Walk, jog or play on National Pet Day, April 11."
        case .earthDay: return "Walk, jog or play on Earth Day, April 22."
        case .dogDay: return "Walk, jog or play on National Dog Day, August 26."
        case .halloween: return "Walk, jog or play on October 31."
        case .thanksgiving: return "Walk, jog or play on Thanksgiving Day."
        case .christmas: return "Walk, jog or play on December 25."
        default: return Badge.challengeInfo[self]?.how ?? ""
        }
    }

    /// A different, playful nudge shown while the badge is still locked.
    var teaser: String {
        switch self {
        case .streak100: return "100 days. Your dog has already cleared their schedule."
        case .streak365: return "365 days in a row. The ultimate good dog energy."
        case .sayCheese: return "That face deserves to be seen. Add a photo."
        case .openBook: return "Allergies? Quirks? Fear of the vacuum? Tell your vet before they find out."
        case .weighToGo: return "The scale is waiting. Bribes (treats) may be required."
        case .scaleModel: return "Regular weigh-ins help your vet spot changes early."
        case .shotCaller: return "Rabies, distemper... no one likes shots, everyone likes records."
        case .boosterClub: return "Add due dates to your vaccines and stay ahead of them."
        case .firstSteps: return "Every legend starts with one leash click. Yours is hanging by the door."
        case .zoomies: return "Somewhere, a leash is begging to go faster."
        case .gameOn: return "The ball is right there. It's been staring at you."
        case .numberTwo: return "Inevitable, really. Everyone poops. Log it with pride."
        case .firstMile: return "1,609 meters of pure sniff potential."
        case .tenMiles: return "Ten miles: roughly 400 trees' worth of neighborhood gossip."
        case .fiftyMiles: return "Almost two marathons. Spread out over time, thankfully."
        case .hundredMiles: return "Long road, short legs, big dreams."
        case .streak3: return "Three days in a row. That's a habit's baby picture."
        case .streak5: return "Five in a row. Your dog is already counting. They can't count. Still."
        case .streak7: return "One full week. The calendar is rooting for you."
        case .streak30: return "A month of showing up. Legends do it daily."
        case .perfectWeek: return "Monday through Sunday, no excuses. Yes, even Monday."
        case .perfectMonth: return "Every day of a month. February is the sneaky easy one."
        case .pupparazzi: return "Seven days of red-carpet-level logging. Get their good side."
        case .dearDiary: return "Thirty days of entries. Your dog's memoir is writing itself."
        case .clockwork: return "Seven poops in seven days. Fiber is a good dog's best friend."
        case .earlyBird: return "Before 7 AM. Coffee optional. Squirrels unaware."
        case .lunchBreak: return "Swap one meeting for one walk. Nobody will notice. Probably."
        case .goldenHour: return "Between 5 and 7 PM, the lighting is extremely flattering."
        case .nightPatrol: return "After 9 PM. Bring a light and an air of mystery."
        case .scenicRoute: return "One walk, one hour. Take the long way around the block."
        case .doubleFeature: return "Two walks in one day. Sequels always have more sniffs."
        case .weekendWarrior: return "A Saturday walk and a Sunday walk. Brunch can wait."
        case .varietyPack: return "Walk, jog and play in one week. Keep 'em guessing."
        case .packLeader: return "Two leashes, zero tangles. Okay, a few tangles."
        case .fetchMarathon: return "Thirty minutes of fetch. Stretch that throwing arm first."
        case .proFetcher: return "25 play sessions. Going pro has never been this slobbery."
        case .centurion: return "100 walks. Your shoes have more to give. Probably."
        case .multitasker: return "Walk and log a poop at the same time. Peak multitasking."
        case .hydrantHistorian: return "50 pees. Each one, a carefully placed message."
        case .scoopTroop: return "100 bathroom breaks. Glamorous? No. Heroic? Absolutely."
        case .birthday: return "Add their birthday, then celebrate with a walk on the big day."
        case .newLeash: return "January 1. New year, same favorite tree."
        case .puppyLove: return "February 14. The only date that always wags back."
        case .petDay: return "April 11. Red carpet optional, leash mandatory."
        case .earthDay: return "April 22. Go outside. That's literally the point."
        case .dogDay: return "August 26. Their day. Act accordingly."
        case .halloween: return "October 31. Costume encouraged. Candy, absolutely not."
        case .thanksgiving: return "Walk off the turkey. Theirs and yours."
        case .christmas: return "December 25. Wrap up warm, then unwrap a walk."
        default: return Badge.challengeInfo[self]?.teaser ?? ""
        }
    }

    var symbol: String {
        switch self {
        case .streak100: return "flame.circle.fill"
        case .streak365: return "trophy.circle.fill"
        case .sayCheese: return "camera.circle.fill"
        case .openBook: return "heart.text.square.fill"
        case .weighToGo: return "scalemass.fill"
        case .scaleModel: return "chart.line.uptrend.xyaxis"
        case .shotCaller: return "syringe.fill"
        case .boosterClub: return "checkmark.shield.fill"
        case .firstSteps: return "pawprint.fill"
        case .zoomies: return "hare.fill"
        case .gameOn: return "gamecontroller.fill"
        case .numberTwo: return "checkmark.seal.fill"
        case .firstMile: return "flag.fill"
        case .tenMiles: return "map.fill"
        case .fiftyMiles: return "binoculars.fill"
        case .hundredMiles: return "mountain.2.fill"
        case .streak3: return "3.circle.fill"
        case .streak5: return "flame.fill"
        case .streak7: return "calendar"
        case .streak30: return "sun.max.fill"
        case .perfectWeek: return "star.circle.fill"
        case .perfectMonth: return "crown.fill"
        case .pupparazzi: return "camera.fill"
        case .dearDiary: return "book.closed.fill"
        case .clockwork: return "clock.fill"
        case .earlyBird: return "sunrise.fill"
        case .lunchBreak: return "fork.knife"
        case .goldenHour: return "sunset.fill"
        case .nightPatrol: return "moon.stars.fill"
        case .scenicRoute: return "leaf.fill"
        case .doubleFeature: return "film.fill"
        case .weekendWarrior: return "sparkles"
        case .varietyPack: return "square.grid.3x3.fill"
        case .packLeader: return "pawprint.circle.fill"
        case .fetchMarathon: return "tennisball.fill"
        case .proFetcher: return "trophy.fill"
        case .centurion: return "shoeprints.fill"
        case .multitasker: return "wand.and.stars"
        case .hydrantHistorian: return "drop.circle.fill"
        case .scoopTroop: return "bag.fill"
        case .birthday: return "birthday.cake.fill"
        case .newLeash: return "party.popper.fill"
        case .puppyLove: return "heart.fill"
        case .petDay: return "star.fill"
        case .earthDay: return "globe.americas.fill"
        case .dogDay: return "medal.fill"
        case .halloween: return "moon.haze.fill"
        case .thanksgiving: return "leaf.circle.fill"
        case .christmas: return "gift.fill"
        default: return Badge.challengeInfo[self]?.symbol ?? "star.fill"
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

    /// The special day a date falls on, if any.
    static func specialDay(_ date: Date, birthday: Date?, calendar: Calendar = .current) -> Badge? {
        let parts = calendar.dateComponents([.month, .day, .weekday], from: date)
        guard let month = parts.month, let day = parts.day else { return nil }
        if let birthday {
            let b = calendar.dateComponents([.month, .day], from: birthday)
            if b.month == month, b.day == day { return .birthday }
        }
        switch (month, day) {
        case (1, 1): return .newLeash
        case (2, 14): return .puppyLove
        case (4, 11): return .petDay
        case (4, 22): return .earthDay
        case (8, 26): return .dogDay
        case (10, 31): return .halloween
        case (12, 25): return .christmas
        default: break
        }
        // Thanksgiving (US): the fourth Thursday of November.
        if month == 11, parts.weekday == 5, (22...28).contains(day) { return .thanksgiving }
        return nil
    }

    /// Badges a single record earns by itself, whatever came before it.
    private static func momentBadges(_ r: ActivityRecord, birthday: Date?, calendar: Calendar) -> [Badge] {
        var found: [Badge] = []
        let minute = minuteOfDay(r.start, calendar)
        if r.kind.isTimed { found.append(.firstSteps) }
        if r.kind == .jog { found.append(.zoomies) }
        if r.kind == .play { found.append(.gameOn) }
        if r.kind == .bathroom, r.bathroom == .poop { found.append(.numberTwo) }
        if r.kind.tracksDistance {
            if minute < 7 * 60 { found.append(.earlyBird) }
            if minute >= 17 * 60, minute < 19 * 60 { found.append(.goldenHour) }
            if minute >= 21 * 60 { found.append(.nightPatrol) }
        }
        if r.kind.isTimed, let special = specialDay(r.start, birthday: birthday, calendar: calendar) {
            found.append(special)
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
    /// Special-day badges can be earned once, ever (the date shown is the first time).
    static func earned(in records: [ActivityRecord], goal: Int, birthday: Date? = nil,
                       now: Date = .now, calendar: Calendar = .current) -> [Badge: Date] {
        var result: [Badge: Date] = [:]
        func give(_ badge: Badge, _ date: Date) { if result[badge] == nil { result[badge] = date } }

        let sorted = records.sorted { $0.start < $1.start }
        let distance = sorted.filter { $0.kind.tracksDistance }
        var miles = 0.0
        var walks = 0, plays = 0, bathrooms = 0, pees = 0
        var walkDays: [Date: Int] = [:]

        // Per-day facts, worked out once.
        var minutesByDay: [Date: Double] = [:]
        var loggedDays = Set<Date>()
        var poopDays = Set<Date>()
        var kindsByDay: [Date: Set<ActivityKind>] = [:]

        for r in sorted {
            let day = calendar.startOfDay(for: r.start)
            loggedDays.insert(day)
            kindsByDay[day, default: []].insert(r.kind)
            if r.kind.isTimed { minutesByDay[day, default: 0] += r.activeSeconds / 60 }

            for badge in momentBadges(r, birthday: birthday, calendar: calendar) { give(badge, r.end) }
            miles += r.miles
            if miles >= 1 { give(.firstMile, r.end) }
            if miles >= 10 { give(.tenMiles, r.end) }
            if miles >= 50 { give(.fiftyMiles, r.end) }
            if miles >= 100 { give(.hundredMiles, r.end) }
            switch r.kind {
            case .walk:
                walks += 1
                if walks >= 100 { give(.centurion, r.end) }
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
                if r.bathroom == .pee {
                    pees += 1
                    if pees >= 50 { give(.hydrantHistorian, r.end) }
                }
                if r.bathroom == .poop {
                    poopDays.insert(day)
                    if distance.contains(where: { $0.start <= r.start && r.start <= $0.end }) { give(.multitasker, r.end) }
                }
            case .jog:
                break
            }
        }

        // Walk forward one day at a time for streaks, perfect weeks and months.
        guard let first = sorted.first else { return result }
        var day = calendar.startOfDay(for: first.start)
        let today = calendar.startOfDay(for: now)
        var goalRun = 0, logRun = 0, poopRun = 0
        var weekAllMet = true, weekKinds = Set<ActivityKind>()
        var monthAllMet = true
        var monthStartedClean = calendar.component(.day, from: day) == 1

        while day <= today {
            let met = Int((minutesByDay[day] ?? 0).rounded()) >= goal
            let weekday = calendar.component(.weekday, from: day)   // 1 = Sunday, 2 = Monday
            let dayOfMonth = calendar.component(.day, from: day)

            if weekday == 2 { weekAllMet = true; weekKinds = [] }
            if dayOfMonth == 1 { monthAllMet = true; monthStartedClean = true }

            goalRun = met ? goalRun + 1 : 0
            if goalRun >= 3 { give(.streak3, day) }
            if goalRun >= 5 { give(.streak5, day) }
            if goalRun >= 7 { give(.streak7, day) }
            if goalRun >= 30 { give(.streak30, day) }
            if goalRun >= 100 { give(.streak100, day) }
            if goalRun >= 365 { give(.streak365, day) }

            logRun = loggedDays.contains(day) ? logRun + 1 : 0
            if logRun >= 7 { give(.pupparazzi, day) }
            if logRun >= 30 { give(.dearDiary, day) }

            poopRun = poopDays.contains(day) ? poopRun + 1 : 0
            if poopRun >= 7 { give(.clockwork, day) }

            if !met { weekAllMet = false; monthAllMet = false }
            weekKinds.formUnion(kindsByDay[day] ?? [])
            if weekKinds.isSuperset(of: [.walk, .jog, .play]) { give(.varietyPack, day) }

            // Sunday closes a Monday-to-Sunday week. Only full weeks count.
            if weekday == 1, weekAllMet,
               let monday = calendar.date(byAdding: .day, value: -6, to: day), monday >= calendar.startOfDay(for: first.start) {
                give(.perfectWeek, day)
            }
            // The last day of the month closes it. Only full months count.
            if let tomorrow = calendar.date(byAdding: .day, value: 1, to: day),
               calendar.component(.day, from: tomorrow) == 1, monthAllMet, monthStartedClean {
                give(.perfectMonth, day)
            }

            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }

    /// Badges a single new record unlocks, judged on the watch from its summary numbers.
    /// The iPhone works out the rest (perfect weeks, logging streaks) from the full history.
    static func newBadges(for record: ActivityRecord, stats: DogStats, birthday: Date? = nil,
                          duringWalk: Bool = false, calendar: Calendar = .current) -> [Badge] {
        let already = Set(stats.earned)
        var found: [Badge] = []
        func check(_ badge: Badge, _ condition: Bool) {
            if condition, !already.contains(badge), !found.contains(badge) { found.append(badge) }
        }

        for badge in momentBadges(record, birthday: birthday, calendar: calendar) { check(badge, true) }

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
            check(.streak100, streak >= 100)
            check(.streak365, streak >= 365)
        }
        return found
    }

    /// Builds the summary numbers for one dog.
    static func stats(for dogID: UUID, goal: Int, birthday: Date? = nil, records all: [ActivityRecord],
                      now: Date = .now, calendar: Calendar = .current) -> DogStats {
        let records = all.filter { $0.dogIDs.contains(dogID) }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let walks = records.filter { $0.kind == .walk }
        return DogStats(
            asOf: now,
            todayMinutes: minutes(on: now, in: records, calendar: calendar),
            goalMinutes: goal,
            streakBeforeToday: streak(endingOn: yesterday, in: records, goal: goal, calendar: calendar),
            totalMiles: records.reduce(0) { $0 + $1.miles },
            earned: Array(earned(in: records, goal: goal, birthday: birthday, now: now, calendar: calendar).keys),
            walkCount: walks.count,
            jogCount: records.filter { $0.kind == .jog }.count,
            playCount: records.filter { $0.kind == .play }.count,
            bathroomCount: records.filter { $0.kind == .bathroom }.count,
            todayWalks: walks.filter { calendar.isDate($0.start, inSameDayAs: now) }.count,
            walkedYesterday: walks.contains { calendar.isDate($0.start, inSameDayAs: yesterday) }
        )
    }
}

/// Facts from the dog's profile that some badges depend on. Built on the iPhone.
struct ProfileFacts {
    var photoAddedAt: Date?
    var profileFilledAt: Date?
    var vaccineDates: [Date] = []
    /// Due dates of vaccines that have one.
    var vaccineDueDates: [Date] = []
    var weighInDates: [Date] = []
}

extension RewardEngine {
    static func profileBadges(_ facts: ProfileFacts, now: Date = .now, calendar: Calendar = .current) -> [Badge: Date] {
        var result: [Badge: Date] = [:]
        if let date = facts.photoAddedAt { result[.sayCheese] = date }
        if let date = facts.profileFilledAt { result[.openBook] = date }
        if let first = facts.weighInDates.min() { result[.weighToGo] = first }
        var months = Set<String>()
        for date in facts.weighInDates.sorted() {
            let parts = calendar.dateComponents([.year, .month], from: date)
            months.insert("\(parts.year ?? 0)-\(parts.month ?? 0)")
            if months.count >= 4 { result[.scaleModel] = date; break }
        }
        if let first = facts.vaccineDates.min() { result[.shotCaller] = first }
        if !facts.vaccineDueDates.isEmpty, facts.vaccineDueDates.allSatisfy({ $0 >= now }) {
            result[.boosterClub] = facts.vaccineDates.max() ?? now
        }
        return result
    }
}

enum StreakText {
    /// "12 days", "3 weeks", "2 months", "1 year" (rounded down), plus the exact day count once it's long.
    static func headline(_ days: Int) -> (big: String, small: String?) {
        func unit(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }
        switch days {
        case ..<14: return (unit(days, "day"), nil)
        case ..<60: return (unit(days / 7, "week"), unit(days, "day"))
        case ..<365: return (unit(days / 30, "month"), unit(days, "day"))
        default: return (unit(days / 365, "year"), unit(days, "day"))
        }
    }
}
