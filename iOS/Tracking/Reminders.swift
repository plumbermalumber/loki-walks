import Foundation
import UserNotifications

/// Optional, gentle nudges. Off until the person turns them on in Settings.
/// Never sends anything before 8 AM or after 9 PM.
enum Reminders {
    static let enabledKey = "remindersOn"
    static let hoursKey = "reminderHours"

    private static let idleID = "loki.idle"
    private static let goalID = "loki.goal"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    static var idleHours: Int {
        let saved = UserDefaults.standard.integer(forKey: hoursKey)
        return saved == 0 ? 5 : saved
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Clears and re-plans today's reminders from the latest activity.
    @MainActor
    static func reschedule(now: Date = .now) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [idleID, goalID])
        guard isEnabled else { return }

        let dogs = DataController.shared.dogs()
        guard let first = dogs.first else { return }
        let records = DataController.shared.records()
        let calendar = Calendar.current
        let name = dogs.count == 1 ? first.name : "Your pack"
        let verb = dogs.count == 1 ? "hasn't" : "haven't"

        // "Hasn't been out since..." reminder.
        if let last = records.map(\.end).max() {
            var fire = last.addingTimeInterval(TimeInterval(idleHours * 3600))
            let morning = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: fire) ?? fire
            let night = calendar.date(bySettingHour: 21, minute: 0, second: 0, of: fire) ?? fire
            if fire < morning { fire = morning }
            if fire > now, fire <= night {
                let time = last.formatted(date: .omitted, time: .shortened)
                schedule(id: idleID, at: fire, now: now,
                         title: "\(name) \(verb) been out since \(time)",
                         body: "A quick sniff around the block counts.")
            }
        }

        // Evening nudge if the first dog's goal isn't met yet.
        let dogRecords = records.filter { $0.dogIDs.contains(first.id) }
        let minutes = RewardEngine.minutes(on: now, in: dogRecords)
        if minutes < first.goalMinutes,
           let evening = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: now), evening > now {
            schedule(id: goalID, at: evening, now: now,
                     title: "\(first.goalMinutes - minutes) min to \(first.name)'s goal",
                     body: "Plenty of daylight left. Probably.")
        }
    }

    /// Vaccine reminders: one a week before each due date, at 10 AM. Always on when a due date is set.
    @MainActor
    static func rescheduleVaccines(now: Date = .now) {
        let center = UNUserNotificationCenter.current()
        let calendar = Calendar.current
        // Same ids replace themselves; only clear reminders for vaccines that no longer exist.
        let current = Set(DataController.shared.dogs().flatMap { DataController.shared.vaccines(for: $0.id) }
            .map { "loki.vaccine.\($0.id.uuidString)" })
        center.getPendingNotificationRequests { requests in
            let stale = requests.map(\.identifier).filter { $0.hasPrefix("loki.vaccine.") && !current.contains($0) }
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
        for dog in DataController.shared.dogs() {
            for shot in DataController.shared.vaccines(for: dog.id) {
                guard let due = shot.due,
                      let weekBefore = calendar.date(byAdding: .day, value: -7, to: due),
                      let fire = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: weekBefore),
                      fire > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = "\(dog.name)'s \(shot.name) is due next week"
                content.body = "Due \(due.formatted(date: .abbreviated, time: .omitted)). Time to call the vet (and hide the treats until after)."
                content.sound = .default
                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                center.add(UNNotificationRequest(identifier: "loki.vaccine.\(shot.id.uuidString)", content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            }
        }
    }

    private static func schedule(id: String, at date: Date, now: Date, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, date.timeIntervalSince(now)), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
