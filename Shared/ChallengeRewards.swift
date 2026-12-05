import Foundation

/// One finished Daily challenge: which dog, which day, and the points for each question
/// (2 exactly right, 1 in the ballpark, 0 missed), keyed by the kind of question.
struct ChallengeResult: Codable, Hashable {
    var dogID: UUID
    /// The start of the day it was played.
    var day: Date
    /// When it was finished.
    var at: Date
    var points: [String: Int]

    var score: Int { points.values.reduce(0, +) }
    var best: Int { points.count * 2 }
    var isPerfect: Bool { !points.isEmpty && score == best }
    var exactCount: Int { points.values.filter { $0 == 2 }.count }
    var closeCount: Int { points.values.filter { $0 == 1 }.count }
}

/// Every Daily challenge played on this iPhone, kept on this iPhone.
enum ChallengeHistory {
    static let key = "challenge.history"

    static func all() -> [ChallengeResult] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([ChallengeResult].self, from: data) else { return [] }
        return list
    }

    static func results(for dogID: UUID) -> [ChallengeResult] {
        all().filter { $0.dogID == dogID }.sorted { $0.at < $1.at }
    }

    static func add(_ result: ChallengeResult) {
        var list = all().filter { !($0.dogID == result.dogID && $0.day == result.day) }
        list.append(result)
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func remove(dogIDs: [UUID]) {
        let list = all().filter { !dogIDs.contains($0.dogID) }
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }
}

extension RewardEngine {
    /// Daily challenge badges for one dog, with the date each was earned.
    static func challengeBadges(_ mine: [ChallengeResult], everyone: [ChallengeResult], birthday: Date?,
                                calendar: Calendar = .current) -> [Badge: Date] {
        var result: [Badge: Date] = [:]
        func give(_ badge: Badge, _ date: Date) { if result[badge] == nil { result[badge] = date } }
        let sorted = mine.sorted { $0.day < $1.day }
        guard !sorted.isEmpty else { return result }

        var played = 0, perfects = 0, exacts = 0, closes = 0
        var playRun = 0, perfectRun = 0
        var previousDay: Date?
        var previous: ChallengeResult?
        var exactByKind: [String: Int] = [:]
        var playedDays = Set<Date>()

        for r in sorted {
            played += 1
            playedDays.insert(r.day)
            let followsYesterday = previousDay.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) } == r.day
            playRun = followsYesterday ? playRun + 1 : 1
            perfectRun = r.isPerfect ? (followsYesterday && previous?.isPerfect == true ? perfectRun + 1 : 1) : 0
            if r.isPerfect { perfects += 1 }
            exacts += r.exactCount
            closes += r.closeCount
            for (kind, points) in r.points where points == 2 { exactByKind[kind, default: 0] += 1 }

            for (badge, mark) in [(Badge.quiz1, 1), (.quiz3, 3), (.quiz7, 7), (.quiz14, 14), (.quiz30, 30),
                                  (.quiz50, 50), (.quiz100, 100), (.quiz200, 200), (.quiz365, 365)] where played >= mark {
                give(badge, r.at)
            }
            for (badge, mark) in [(Badge.quizRun3, 3), (.quizRun7, 7), (.quizRun14, 14), (.quizRun30, 30),
                                  (.quizRun60, 60), (.quizRun100, 100), (.quizRun365, 365)] where playRun >= mark {
                give(badge, r.at)
            }
            for (badge, mark) in [(Badge.perfect1, 1), (.perfect5, 5), (.perfect10, 10), (.perfect25, 25),
                                  (.perfect50, 50), (.perfect100, 100)] where perfects >= mark {
                give(badge, r.at)
            }
            if perfectRun >= 3 { give(.perfectRun3, r.at) }
            if perfectRun >= 7 { give(.perfectRun7, r.at) }
            for (badge, mark) in [(Badge.exact10, 10), (.exact50, 50), (.exact100, 100), (.exact250, 250), (.exact500, 500)]
                where exacts >= mark {
                give(badge, r.at)
            }
            for (badge, mark) in [(Badge.close10, 10), (.close50, 50), (.close100, 100)] where closes >= mark {
                give(badge, r.at)
            }
            // The first exact answer for each kind of question.
            let firsts: [(String, Badge)] = [("poopTime", .knowPoop), ("peeCount", .knowPee), ("walkCount", .knowWalks),
                                             ("longest", .knowLongest), ("distance", .knowDistance), ("vaccine", .knowVaccine),
                                             ("vet", .knowVet), ("weight", .knowWeight), ("mood", .knowMood), ("birthday", .knowBirthday)]
            for (kind, badge) in firsts where (exactByKind[kind] ?? 0) >= 1 { give(badge, r.at) }
            // Mastery: the same kind of question, right again and again.
            let masters: [(String, Int, Badge)] = [("poopTime", 10, .masterPoop), ("peeCount", 10, .masterPee),
                                                   ("walkCount", 10, .masterWalks), ("weight", 5, .masterWeight),
                                                   ("mood", 10, .masterMood)]
            for (kind, mark, badge) in masters where (exactByKind[kind] ?? 0) >= mark { give(badge, r.at) }
            if firsts.allSatisfy({ (exactByKind[$0.0] ?? 0) >= 1 }) { give(.knowItAll, r.at) }

            // A zero, then a perfect score the very next day.
            if r.isPerfect, followsYesterday, previous?.score == 0 { give(.comeback, r.at) }
            let hour = calendar.component(.hour, from: r.at)
            if hour < 8 { give(.quizEarly, r.at) }
            if hour >= 22 { give(.quizLate, r.at) }
            if calendar.component(.weekday, from: r.day) == 1,
               let saturday = calendar.date(byAdding: .day, value: -1, to: r.day), playedDays.contains(saturday) {
                give(.quizWeekend, r.at)
            }
            // Every answer in the ballpark, none exactly. Close counts, in horseshoes.
            if r.points.count >= 3, r.closeCount == r.points.count { give(.horseshoes, r.at) }
            // Played for another dog the same day too.
            if everyone.contains(where: { $0.day == r.day && $0.dogID != r.dogID }) { give(.packProfessor, r.at) }
            if let birthday {
                let b = calendar.dateComponents([.month, .day], from: birthday)
                if calendar.dateComponents([.month, .day], from: r.day) == b { give(.quizBirthday, r.at) }
            }
            // Every day of a calendar month.
            if let range = calendar.range(of: .day, in: .month, for: r.day),
               calendar.component(.day, from: r.day) == range.count,
               let first = calendar.date(from: calendar.dateComponents([.year, .month], from: r.day)),
               (0..<range.count).allSatisfy({ offset in
                   calendar.date(byAdding: .day, value: offset, to: first).map { playedDays.contains($0) } ?? false
               }) {
                give(.quizMonth, r.at)
            }
            previousDay = r.day
            previous = r
        }
        return result
    }
}

extension Badge {
    var isChallenge: Bool { Badge.challengeInfo[self] != nil }

    /// Title, the line when earned, how to earn it, the locked teaser, and the symbol.
    static let challengeInfo: [Badge: (title: String, line: String, how: String, teaser: String, symbol: String)] = [
        .quiz1: ("First Question", "First Daily challenge done. The quiz has begun.", "Finish a Daily challenge.", "Three questions. One dog. How hard can it be?", "questionmark.bubble.fill"),
        .quiz3: ("Pop Quiz Regular", "Three challenges played. You keep coming back.", "Finish 3 Daily challenges.", "Three quizzes in, and you'll know the vibe.", "3.square.fill"),
        .quiz7: ("Week of Wisdom", "Seven challenges. Your dog is impressed (probably).", "Finish 7 Daily challenges.", "Seven quizzes. One very observant owner.", "7.square.fill"),
        .quiz14: ("Two-Week Thinker", "Fourteen challenges. Big brain energy.", "Finish 14 Daily challenges.", "Two weeks of quizzes. The neurons are wagging.", "brain.head.profile"),
        .quiz30: ("Monthly Mastermind", "Thirty challenges. Practically a dog scholar.", "Finish 30 Daily challenges.", "Thirty quizzes. Get the tweed jacket ready.", "graduationcap.fill"),
        .quiz50: ("Half-Century Quizzer", "Fifty challenges answered. Remarkable focus.", "Finish 50 Daily challenges.", "Fifty quizzes. That's a lot of poop trivia.", "50.circle.fill"),
        .quiz100: ("Century of Questions", "100 challenges. You might know this dog better than they do.", "Finish 100 Daily challenges.", "100 quizzes. Legend status loading.", "seal.fill"),
        .quiz200: ("Trivia Titan", "200 challenges. Unstoppable.", "Finish 200 Daily challenges.", "200 quizzes. The dog is starting to suspect something.", "crown.fill"),
        .quiz365: ("Quiz of the Year", "365 challenges. A full year of knowing your dog.", "Finish 365 Daily challenges.", "A year of quizzes. Heroic. Slightly obsessive. Perfect.", "trophy.circle.fill"),
        .quizRun3: ("Curious Streak", "Three days of challenges in a row.", "Play the Daily challenge 3 days in a row.", "Three days in a row. Curiosity is a habit.", "flame"),
        .quizRun7: ("Seven Day Scholar", "A full week of daily challenges.", "Play the Daily challenge 7 days in a row.", "A week without missing a quiz. You can do it.", "flame.fill"),
        .quizRun14: ("Fortnight of Facts", "Two weeks of challenges, every single day.", "Play the Daily challenge 14 days in a row.", "Fourteen days straight. Facts don't sleep.", "calendar.badge.checkmark"),
        .quizRun30: ("Quiz Habit", "Thirty days in a row. It's a habit now.", "Play the Daily challenge 30 days in a row.", "Thirty days. Habit formed. Treats earned.", "calendar.circle.fill"),
        .quizRun60: ("Unbroken Brain", "Sixty days straight. Incredible.", "Play the Daily challenge 60 days in a row.", "Sixty days in a row. The streak is the real treat.", "bolt.circle.fill"),
        .quizRun100: ("100 Day Mind", "100 days in a row. Absolutely unstoppable.", "Play the Daily challenge 100 days in a row.", "100 days without missing a quiz. Big if true.", "flame.circle.fill"),
        .quizRun365: ("Year-Round Genius", "Every day for a year. Unreal.", "Play the Daily challenge 365 days in a row.", "Every day for a year. The ultimate dog nerd.", "sparkles"),
        .perfect1: ("Flawless", "A perfect score. Every answer, spot on.", "Get every question in a Daily challenge exactly right.", "Every answer exactly right. Just once. You've got this.", "star.fill"),
        .perfect5: ("Five Star Owner", "Five perfect scores. Show-off.", "Get 5 perfect scores.", "Five perfect days. The dog is taking notes.", "star.circle.fill"),
        .perfect10: ("Perfect Ten", "Ten perfect scores. A true ten.", "Get 10 perfect scores.", "Ten perfect quizzes. Judges' scores: all tens.", "10.circle.fill"),
        .perfect25: ("Know Your Dog", "Twenty-five perfect scores.", "Get 25 perfect scores.", "25 perfect quizzes. Your dog has no secrets left.", "star.square.fill"),
        .perfect50: ("Mind Reader", "Fifty perfect scores. Are you reading their mind?", "Get 50 perfect scores.", "50 perfect quizzes. Telepathy suspected.", "eye.fill"),
        .perfect100: ("Dog Whisperer", "100 perfect scores. The highest honor.", "Get 100 perfect scores.", "100 perfect quizzes. Whisper level: expert.", "wand.and.stars"),
        .perfectRun3: ("Hat Trick", "Perfect three days running.", "Get a perfect score 3 days in a row.", "Three perfect days in a row. Hat optional.", "3.circle.fill"),
        .perfectRun7: ("Perfect Week of Wits", "Perfect every day for a week. Wow.", "Get a perfect score 7 days in a row.", "Seven perfect days in a row. Bring your A game.", "medal.fill"),
        .exact10: ("Sharp Shooter", "Ten answers exactly right.", "Get 10 answers exactly right.", "Ten bull's-eyes. Aim carefully.", "scope"),
        .exact50: ("Bull's-Eye Buddy", "Fifty exact answers.", "Get 50 answers exactly right.", "Fifty exact answers. Precision is a love language.", "target"),
        .exact100: ("Precision Pup Parent", "100 answers exactly right.", "Get 100 answers exactly right.", "100 exact answers. Rulers are jealous.", "ruler.fill"),
        .exact250: ("Detail Detective", "250 exact answers. Nothing gets past you.", "Get 250 answers exactly right.", "250 exact answers. Magnifying glass recommended.", "magnifyingglass.circle.fill"),
        .exact500: ("Encyclopedia Dog-tannica", "500 exact answers. A walking reference book.", "Get 500 answers exactly right.", "500 exact answers. Volume one of your dog's life.", "books.vertical.fill"),
        .close10: ("Ballpark Buddy", "Ten answers in the ballpark. Close counts.", "Get 10 answers in the ballpark.", "Close enough, ten times over.", "hand.thumbsup.fill"),
        .close50: ("Good Guesser", "Fifty ballpark answers. Great instincts.", "Get 50 answers in the ballpark.", "Fifty close calls. Instincts: excellent.", "hand.raised.fingers.spread.fill"),
        .close100: ("Gut Feeling", "100 ballpark answers. Trust that gut.", "Get 100 answers in the ballpark.", "100 close calls. Your gut has a great memory.", "heart.circle.fill"),
        .knowPoop: ("Poop Prophet", "Called the poop time exactly. A rare gift.", "Answer a poop-time question exactly right.", "What time was the poop? Some people just know.", "clock.badge.checkmark.fill"),
        .knowPee: ("Pee Counter", "Counted the pees exactly. Every tree accounted for.", "Answer a pee-count question exactly right.", "How many pees? Every tree remembers. Do you?", "drop.fill"),
        .knowWalks: ("Walk Tally", "Counted the walks exactly.", "Answer a walk-count question exactly right.", "How many walks this week? Count carefully.", "figure.walk"),
        .knowLongest: ("Long Haul Memory", "Remembered the longest walk to the minute.", "Answer a longest-walk question exactly right.", "Which walk went longest? Your legs remember.", "timer"),
        .knowDistance: ("Human Odometer", "Guessed the distance on the nose.", "Answer a distance question exactly right.", "How far did you go? Your feet know.", "map.fill"),
        .knowVaccine: ("Shot Scholar", "Knew the next shot date. Your vet approves.", "Answer a vaccine question exactly right.", "When's the next shot? Your vet would love to know you know.", "syringe.fill"),
        .knowVet: ("Appointment Ace", "Knew the next vet visit by heart.", "Answer a vet-visit question exactly right.", "When's the next vet visit? No peeking.", "stethoscope"),
        .knowWeight: ("Scale Sense", "Knew their weight exactly. No scale needed.", "Answer a weight question exactly right.", "How much do they weigh? Lift with your knees.", "scalemass.fill"),
        .knowMood: ("Mood Ring", "Picked the mood of the week. Empathy unlocked.", "Answer a mood question right.", "What was the mood this week? You felt it too.", "face.smiling.inverse"),
        .knowBirthday: ("Birthday Brain", "Knew the birthday by heart. Of course you did.", "Answer a birthday question exactly right.", "When's the birthday? Cake depends on it.", "birthday.cake.fill"),
        .masterPoop: ("Poop Oracle", "Ten poop times exactly right. Truly gifted.", "Answer 10 poop-time questions exactly right.", "Ten perfect poop times. Destiny awaits.", "sparkle.magnifyingglass"),
        .masterPee: ("Hydrant Historian Pro", "Ten pee counts exactly right.", "Answer 10 pee-count questions exactly right.", "Ten perfect pee counts. The trees salute you.", "drop.circle.fill"),
        .masterWalks: ("Step Statistician", "Ten walk counts exactly right.", "Answer 10 walk-count questions exactly right.", "Ten perfect walk counts. Spreadsheet energy.", "chart.bar.fill"),
        .masterWeight: ("Human Scale", "Five weights exactly right.", "Answer 5 weight questions exactly right.", "Five perfect weigh-ins, guessed. Impressive.", "gauge.with.dots.needle.bottom.50percent"),
        .masterMood: ("Empath", "Ten moods right. You just get them.", "Answer 10 mood questions right.", "Ten moods right. Emotional intelligence: dog edition.", "heart.text.square.fill"),
        .knowItAll: ("Know-It-All", "Every kind of question, answered exactly right at least once.", "Get every kind of Daily challenge question exactly right at least once.", "Poop times, shots, moods, birthdays... master them all.", "checkmark.seal.fill"),
        .comeback: ("Comeback Kid", "Zero one day, perfect the next. What a turnaround.", "Score 0, then a perfect score the very next day.", "A rough day, then a perfect one. Everybody loves a comeback.", "arrow.uturn.up.circle.fill"),
        .quizEarly: ("Morning Brain", "A challenge before 8 AM. Sharp already.", "Finish a Daily challenge before 8 AM.", "Quiz before breakfast. Theirs and yours.", "sunrise.fill"),
        .quizLate: ("Midnight Scholar", "A challenge after 10 PM. Night owl wisdom.", "Finish a Daily challenge after 10 PM.", "A late-night quiz. The dog is asleep. You are not.", "moon.stars.fill"),
        .quizWeekend: ("Weekend Wits", "Challenges on Saturday and Sunday.", "Play the Daily challenge on a Saturday and the Sunday after.", "Saturday and Sunday quizzes. Brains don't take weekends off.", "sparkles.rectangle.stack.fill"),
        .horseshoes: ("Horseshoes", "Every answer in the ballpark. Close counts in horseshoes.", "Get every answer in a challenge in the ballpark, none exact.", "All close, none exact. Harder than it sounds.", "u.circle.fill"),
        .packProfessor: ("Pack Professor", "Quizzed on more than one dog in a day.", "Play the Daily challenge for two dogs on the same day.", "Two dogs, two quizzes, one very busy brain.", "pawprint.circle.fill"),
        .quizBirthday: ("Birthday Quiz", "A challenge on their birthday. Party trivia!", "Play the Daily challenge on your dog's birthday.", "On their birthday, play the quiz. Cake after.", "gift.fill"),
        .quizMonth: ("Month of Smarts", "A challenge every day of a whole month.", "Play the Daily challenge every day of a calendar month.", "Every day of a month. February counts too.", "calendar")
    ]
}
