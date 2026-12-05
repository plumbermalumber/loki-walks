import Foundation
@preconcurrency import UserNotifications

/// Every notification LOKI can send. Each one can be switched off on its own in Settings.
/// Nothing is ever sent before 8 AM or after 9 PM.
enum Reminders {
    enum Kind: String, CaseIterable, Identifiable {
        case daily, goal, streak, idle, weekly, bathroom, mood, vaccines, care, birthdays

        var id: String { rawValue }

        var title: String {
            switch self {
            case .daily: return "Daily walk check-in"
            case .goal: return "Goal nudge"
            case .streak: return "Streak saver"
            case .idle: return "Long gap"
            case .weekly: return "Weekly recap"
            case .bathroom: return "Potty pattern"
            case .mood: return "Mood check-in"
            case .vaccines: return "Vet and vaccine reminders"
            case .care: return "Care and medicine"
            case .birthdays: return "Birthdays"
            }
        }

        var detail: String {
            switch self {
            case .daily: return "\"Have you taken Biscuit for a walk today?\" Only if nothing's logged yet."
            case .goal: return "At 6 PM, if today's goal isn't met."
            case .streak: return "At 7:30 PM, if a streak of 3+ days is about to break."
            case .idle: return "When it's been a while since the last outing."
            case .weekly: return "Sunday evening: how the week went."
            case .bathroom: return "When it's been longer than usual since the last pee or poop, based on the last two weeks you logged."
            case .mood: return "\"How's Biscuit feeling?\" Answer right from the notification. Skipped if you already logged one."
            case .vaccines: return "A week before a vaccine is due, and the evening before a vet visit."
            case .care: return "When a nail trim, brushing, grooming or a medicine is due, at the time you set for each."
            case .birthdays: return "The morning of your dog's birthday."
            }
        }

        var defaultOn: Bool { self != .idle }
        var key: String { "notify.\(rawValue)" }
    }

    static let hoursKey = "reminderHours"
    /// How many mood check-ins a day: 1, 2 or 3.
    static let moodTimesKey = "notify.moodTimes"
    static let moodCategory = "LOKI_MOOD"
    static let pottyCategory = "LOKI_WALKPOTTY"

    static var moodTimes: Int {
        let saved = UserDefaults.standard.integer(forKey: moodTimesKey)
        return saved == 0 ? 2 : min(3, saved)
    }

    /// Minutes after midnight for each mood check-in.
    static var moodSlots: [Int] {
        switch moodTimes {
        case 1: return [19 * 60]
        case 3: return [9 * 60 + 30, 14 * 60, 19 * 60 + 30]
        default: return [12 * 60 + 30, 19 * 60]
        }
    }

    /// The four quick answers on a mood notification. Tapping the notification itself opens all seven.
    static let quickMoods: [DogMood] = [.happy, .calm, .tired, .unwell]

    /// Registers the buttons that appear on mood and after-walk notifications.
    static func registerCategories() {
        let moodActions = quickMoods.map { UNNotificationAction(identifier: "mood.\($0.rawValue)", title: $0.title, options: []) }
        let mood = UNNotificationCategory(identifier: moodCategory, actions: moodActions, intentIdentifiers: [], options: [])
        let potty = UNNotificationCategory(identifier: pottyCategory, actions: [
            UNNotificationAction(identifier: "potty.pee", title: "Pee", options: []),
            UNNotificationAction(identifier: "potty.poop", title: "Poop", options: []),
            UNNotificationAction(identifier: "potty.both", title: "Both", options: []),
            UNNotificationAction(identifier: "potty.none", title: "Neither", options: [])
        ], intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([mood, potty])
    }

    /// Right after a walk or jog with no pee or poop logged, while LOKI isn't open:
    /// a notification with Pee, Poop, Both and Neither buttons.
    static func askAboutPotty(after record: ActivityRecord, names: String) {
        guard record.kind == .walk || record.kind == .jog else { return }
        let content = UNMutableNotificationContent()
        content.title = "Any pee or poop on that \(record.kind.title.lowercased())?"
        content.body = "\(record.minutes) min with \(names), ended \(record.end.formatted(date: .omitted, time: .shortened)). Press and hold to log it."
        content.sound = .default
        content.categoryIdentifier = pottyCategory
        content.userInfo = ["dogIDs": record.dogIDs.map(\.uuidString), "at": record.end.addingTimeInterval(-60).timeIntervalSince1970,
                            "record": record.id.uuidString]
        let request = UNNotificationRequest(identifier: "potty.\(record.id.uuidString)", content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 90, repeats: false))
        UNUserNotificationCenter.current().add(request)
    }

    static func cancelPottyQuestions() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("potty.") })
        }
    }
    /// Minutes after midnight for the daily check-in.
    static let dailyTimeKey = "notify.dailyMinutes"
    private static let askedKey = "notify.asked"

    static func isOn(_ kind: Kind) -> Bool {
        UserDefaults.standard.object(forKey: kind.key) as? Bool ?? kind.defaultOn
    }

    static var idleHours: Int {
        let saved = UserDefaults.standard.integer(forKey: hoursKey)
        return saved == 0 ? 5 : saved
    }

    static var dailyMinutes: Int {
        UserDefaults.standard.object(forKey: dailyTimeKey) as? Int ?? 17 * 60
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Asks once, the first time there's a dog to remind people about.
    static func askOnce() async {
        guard !UserDefaults.standard.bool(forKey: askedKey) else { return }
        let hasDog = await MainActor.run { !DataController.shared.dogs().isEmpty }
        guard hasDog else { return }
        UserDefaults.standard.set(true, forKey: askedKey)
        _ = await requestPermission()
        await MainActor.run { reschedule() }
    }

    /// Kept so older calls still work.
    @MainActor static func rescheduleVaccines() { reschedule() }

    /// Works out every upcoming notification from the latest data and replaces the old ones.
    @MainActor
    static func reschedule(now: Date = .now) {
        let center = UNUserNotificationCenter.current()
        let calendar = Calendar.current
        let dogs = DataController.shared.dogs()
        var planned: [UNNotificationRequest] = []

        func add(_ id: String, at date: Date, _ title: String, _ body: String, category: String? = nil, info: [String: Any] = [:]) {
            guard date > now else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            if let category { content.categoryIdentifier = category }
            content.userInfo = info
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            planned.append(UNNotificationRequest(identifier: id, content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
        func at(_ day: Date, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }

        if let first = dogs.first {
            let records = DataController.shared.records()
            let name = dogs.count == 1 ? first.name : "the pack"
            let mine = records.filter { $0.dogIDs.contains(first.id) }

            // Daily check-in, for the next week. Today's is skipped once something's logged.
            if isOn(.daily) {
                let lines = ["A sniff a day keeps the zoomies away.",
                             "The leash is by the door. Just saying.",
                             "Someone's been staring at you. It's \(name).",
                             "Fresh air: good for dogs, suspiciously good for humans too.",
                             "Tap Walk on your watch. The rest is tail wags."]
                let walkedToday = records.contains { $0.kind.isTimed && calendar.isDateInToday($0.start) }
                for offset in 0..<7 {
                    guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
                    if offset == 0 && walkedToday { continue }
                    let time = at(day, dailyMinutes / 60, dailyMinutes % 60)
                    let stamp = calendar.dateComponents([.year, .month, .day], from: day)
                    add("loki.daily.\(stamp.year ?? 0)-\(stamp.month ?? 0)-\(stamp.day ?? 0)", at: time,
                        "Have you taken \(name) for a walk today?", lines[offset % lines.count])
                }
            }

            // Evening goal nudge.
            let today = RewardEngine.minutes(on: now, in: mine)
            if isOn(.goal), today < first.goalMinutes {
                add("loki.goal", at: at(now, 18), "\(first.goalMinutes - today) min to \(first.name)'s goal",
                    "Plenty of daylight left. Probably.")
            }

            // Streak saver.
            let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
            let streak = RewardEngine.streak(endingOn: yesterday, in: mine, goal: first.goalMinutes)
            if isOn(.streak), streak >= 3, today < first.goalMinutes {
                add("loki.streak", at: at(now, 19, 30), "Don't break \(first.name)'s \(streak)-day streak",
                    "\(first.goalMinutes - today) more minutes keeps it alive.")
            }

            // Long gap since the last outing.
            if isOn(.idle), let last = records.map(\.end).max() {
                var fire = last.addingTimeInterval(TimeInterval(idleHours * 3600))
                if fire < at(fire, 8) { fire = at(fire, 8) }
                if fire <= at(fire, 21) {
                    add("loki.idle", at: fire, "\(name.prefix(1).uppercased() + name.dropFirst()) hasn't been out since \(last.formatted(date: .omitted, time: .shortened))",
                        "A quick sniff around the block counts.")
                }
            }

            // Weekly recap, next Sunday at 6 PM.
            if isOn(.weekly),
               let sunday = calendar.nextDate(after: now, matching: DateComponents(hour: 18, minute: 0, weekday: 1),
                                              matchingPolicy: .nextTime) {
                add("loki.weekly", at: sunday, "\(first.name)'s week in walks", "Tap to see how it went. Spoiler: someone's a good dog.")
            }
        }

        // Potty pattern: plain math on the last two weeks, no AI and nothing leaves the phone.
        if isOn(.bathroom) {
            let records = DataController.shared.records()
            for dog in dogs {
                let mine = records.filter { $0.kind == .bathroom && $0.dogIDs.contains(dog.id) }
                for type in [BathroomType.pee, .poop] {
                    guard let pattern = BathroomPattern.make(mine.filter { $0.bathroom == type }.map(\.end), type: type, now: now),
                          let last = pattern.last else { continue }
                    var fire = last.addingTimeInterval(pattern.typical * (type == .pee ? 1.25 : 1.3))
                    if fire < at(fire, 8) { fire = at(fire, 8) }
                    guard fire <= at(fire, 21) else { continue }
                    let word = type == .pee ? "pee" : "poop"
                    add("loki.bathroom.\(type == .pee ? "pee" : "poop").\(dog.id.uuidString)", at: fire,
                        "Potty break for \(dog.name)?",
                        "\(dog.name) usually needs to \(word) about every \(BathroomPattern.hours(pattern.typical)). It's been a bit longer than that.")
                }
            }
        }

        // Mood check-ins, for the next three days. A slot is skipped once a mood is logged since the one before.
        if isOn(.mood), let dog = dogs.first(where: { DataController.shared.defaultDogIDs().contains($0.id) }) ?? dogs.first {
            let moods = DataController.shared.moods().filter { $0.dogID == dog.id }
            let slots = moodSlots
            let asks = ["How's \(dog.name) feeling?", "Mood check: how's \(dog.name)?", "Quick one: how's \(dog.name) doing?"]
            let lines = ["One tap is plenty. Press and hold to answer.",
                         "Happy, calm, tired? Press and hold to answer.",
                         "Over time this becomes \(dog.name)'s mood chart."]
            for offset in 0..<3 {
                guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
                for (index, minutes) in slots.enumerated() {
                    let time = at(day, minutes / 60, minutes % 60)
                    let windowStart = index == 0 ? calendar.startOfDay(for: day) : at(day, slots[index - 1] / 60, slots[index - 1] % 60)
                    if moods.contains(where: { $0.date >= windowStart && $0.date <= time }) { continue }
                    let stamp = calendar.dateComponents([.year, .month, .day], from: day)
                    add("loki.mood.\(stamp.year ?? 0)-\(stamp.month ?? 0)-\(stamp.day ?? 0).\(index)", at: time,
                        asks[(offset + index) % asks.count], lines[(offset + index) % lines.count],
                        category: moodCategory, info: ["dogID": dog.id.uuidString])
                }
            }
        }

        // Birthdays, the morning of.
        if isOn(.birthdays) {
            for dog in dogs {
                guard let birthday = dog.birthday else { continue }
                let parts = calendar.dateComponents([.month, .day], from: birthday)
                if let next = calendar.nextDate(after: calendar.startOfDay(for: now),
                                                 matching: DateComponents(month: parts.month, day: parts.day, hour: 9),
                                                 matchingPolicy: .nextTime) {
                    add("loki.birthday.\(dog.id.uuidString)", at: next, "Happy birthday, \(dog.name)! 🎂",
                        "Any walk today earns the Birthday Zoomies badge. Extra sniffs are mandatory.")
                }
            }
        }

        // Vaccines, a week before they're due.
        if isOn(.vaccines) {
            for dog in dogs {
                for shot in DataController.shared.vaccines(for: dog.id) {
                    guard let due = shot.due, let weekBefore = calendar.date(byAdding: .day, value: -7, to: due) else { continue }
                    add("loki.vaccine.\(shot.id.uuidString)", at: at(weekBefore, 10),
                        "\(dog.name)'s \(shot.name) is due next week",
                        "Due \(due.formatted(date: .abbreviated, time: .omitted)). Time to call the vet (and hide the treats until after).")
                }
                // The evening before a vet visit.
                if let visit = dog.nextVetVisit, let dayBefore = calendar.date(byAdding: .day, value: -1, to: visit) {
                    let place = dog.vetName.isEmpty ? "" : " at \(dog.vetName)"
                    add("loki.vet.\(dog.id.uuidString)", at: at(dayBefore, 18),
                        "\(dog.name)'s vet visit is tomorrow",
                        "\(visit.formatted(date: .omitted, time: .shortened))\(place). Bring your questions (and a treat for after).")
                }
            }
        }

        // Care: nail trims, brushing, grooming and medicine, each when it's next due.
        // Something not done yet gets one more reminder at the next reminder time.
        if isOn(.care) {
            let logs = DataController.shared.careLogs()
            for item in DataController.shared.careItems() where item.reminds && !item.paused {
                guard let dog = dogs.first(where: { $0.id == item.dogID }) else { continue }
                var when = CareSchedule.nextDue(item, in: logs, calendar: calendar)
                if when <= now {
                    if item.everyHours < 24 {
                        when = now.addingTimeInterval(3600)
                    } else {
                        let time = at(now, item.remindMinutes / 60, item.remindMinutes % 60)
                        when = time > now ? time : (calendar.date(byAdding: .day, value: 1, to: time) ?? time)
                    }
                }
                let (title, body): (String, String) = {
                    switch item.kind {
                    case .medication:
                        let dose = item.dose.trimmingCharacters(in: .whitespaces)
                        return ("Time for \(dog.name)'s \(item.title)",
                                (dose.isEmpty ? "" : "\(dose). ") + "Tap Given in LOKI once it's done, so nobody gives it twice.")
                    case .teeth:
                        return ("Brush \(dog.name)'s teeth", "Thirty seconds a side. Fresh breath for everyone.")
                    case .nails:
                        return ("\(dog.name)'s nails are due a trim", "Click, click on the floor? That's the sign. Treats ready.")
                    case .grooming:
                        return ("\(dog.name) is due for grooming", "Time to book the groomer, or get the brush out.")
                    }
                }()
                add("loki.care.\(item.id.uuidString)", at: when, title, body)
            }
        }

        // Replace everything LOKI had scheduled with the new plan.
        let keep = Set(planned.map(\.identifier))
        center.getPendingNotificationRequests { pending in
            let stale = pending.map(\.identifier).filter { $0.hasPrefix("loki.") && !keep.contains($0) }
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
        for request in planned { center.add(request) }
    }
}


/// How often a dog usually pees or poops, from the times the person logged.
/// Only daytime gaps count for pee (overnight is always long). Needs enough history to be fair.
struct BathroomPattern {
    let typical: TimeInterval
    let last: Date?

    static func make(_ times: [Date], type: BathroomType, now: Date = .now) -> BathroomPattern? {
        let recent = times.filter { $0 > now.addingTimeInterval(-14 * 86_400) && $0 <= now }.sorted()
        guard recent.count >= 2 else { return nil }
        let maxGap: TimeInterval = type == .pee ? 10 * 3600 : 36 * 3600
        let minGap: TimeInterval = 30 * 60
        let gaps = zip(recent.dropFirst(), recent).map { $0.timeIntervalSince($1) }.filter { $0 >= minGap && $0 <= maxGap }.sorted()
        guard gaps.count >= (type == .pee ? 6 : 4) else { return nil }
        return BathroomPattern(typical: gaps[gaps.count / 2], last: recent.last)
    }

    static func hours(_ seconds: TimeInterval) -> String {
        let hours = seconds / 3600
        if hours < 1.5 { return "hour" }
        return hours.truncatingRemainder(dividingBy: 1) >= 0.25 && hours < 6
            ? String(format: "%.1f hours", hours) : "\(Int(hours.rounded())) hours"
    }
}

/// A gentle estimate of when the next pee or poop is likely, from the dog's own last two weeks.
/// Plain math on this iPhone (the usual gap since the last one, and the usual times of day). Always called an estimate.
struct BathroomForecast {
    /// Shown on Today only if this is on (Settings, AI helpers). Off by default.
    static let showKey = "today.pottyForecast"

    let next: Date
    /// Usual hours of the day, most common first, like [7, 18].
    let usualHours: [Int]

    static func make(_ times: [Date], type: BathroomType, now: Date = .now) -> BathroomForecast? {
        guard let pattern = BathroomPattern.make(times, type: type, now: now), let last = pattern.last else { return nil }
        var next = last.addingTimeInterval(pattern.typical)
        // Long overdue means the pattern says little now.
        if next < now.addingTimeInterval(-pattern.typical) { return nil }
        if next < now { next = now }
        return BathroomForecast(next: next, usualHours: usualHours(times, now: now))
    }

    /// The hours that show up most over the last two weeks (at least 3 times each), up to three.
    static func usualHours(_ times: [Date], now: Date = .now) -> [Int] {
        let cal = Calendar.current
        let recent = times.filter { $0 > now.addingTimeInterval(-14 * 86_400) && $0 <= now }
        var counts: [Int: Int] = [:]
        for time in recent { counts[cal.component(.hour, from: time), default: 0] += 1 }
        return counts.filter { $0.value >= 3 }
            .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .prefix(3).map(\.key).sorted()
    }

    /// "around 3:40 PM", or "any time now".
    var nextText: String {
        if next.timeIntervalSinceNow < 10 * 60 { return "any time now" }
        let day = Calendar.current.isDateInToday(next) ? "" : " tomorrow"
        return "around \(next.formatted(date: .omitted, time: .shortened))\(day)"
    }

    /// "7 AM, 12 PM and 6 PM"
    var hoursText: String {
        let names = usualHours.map { hour -> String in
            let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
            return date.formatted(.dateTime.hour())
        }
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + names.last!
        }
    }
}
