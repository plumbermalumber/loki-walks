import Foundation
import UserNotifications

/// Every notification LOKI can send. Each one can be switched off on its own in Settings.
/// Nothing is ever sent before 8 AM or after 9 PM.
enum Reminders {
    enum Kind: String, CaseIterable, Identifiable {
        case daily, goal, streak, idle, weekly, vaccines, birthdays

        var id: String { rawValue }

        var title: String {
            switch self {
            case .daily: return "Daily walk check-in"
            case .goal: return "Goal nudge"
            case .streak: return "Streak saver"
            case .idle: return "Long gap"
            case .weekly: return "Weekly recap"
            case .vaccines: return "Vaccine reminders"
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
            case .vaccines: return "A week before a vaccine is due."
            case .birthdays: return "The morning of your dog's birthday."
            }
        }

        var defaultOn: Bool { self != .idle }
        var key: String { "notify.\(rawValue)" }
    }

    static let hoursKey = "reminderHours"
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

        func add(_ id: String, at date: Date, _ title: String, _ body: String) {
            guard date > now else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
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
