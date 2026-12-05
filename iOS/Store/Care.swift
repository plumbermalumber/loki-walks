import Foundation
import SwiftData
import SwiftUI

/// The kinds of care LOKI keeps track of, each with a sensible starting schedule
/// from common vet guidance. Every schedule can be changed.
enum CareKind: String, CaseIterable, Identifiable, Codable {
    case nails, teeth, grooming, medication

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nails: return "Nail trim"
        case .teeth: return "Teeth brushing"
        case .grooming: return "Grooming"
        case .medication: return "Medication"
        }
    }

    /// What it's called once done: "Nails trimmed".
    var doneWord: String {
        switch self {
        case .nails: return "Nails trimmed"
        case .teeth: return "Teeth brushed"
        case .grooming: return "Groomed"
        case .medication: return "Given"
        }
    }

    var symbol: String {
        switch self {
        case .nails: return "scissors"
        case .teeth: return "mouth.fill"
        case .grooming: return "bubbles.and.sparkles.fill"
        case .medication: return "pills.fill"
        }
    }

    var tint: Color {
        switch self {
        case .nails: return .lokiPeach
        case .teeth: return .lokiSky
        case .grooming: return .lokiLilac
        case .medication: return .lokiMint
        }
    }

    /// The starting schedule, in hours.
    var defaultHours: Int {
        switch self {
        case .nails: return 21 * 24
        case .teeth: return 24
        case .grooming: return 42 * 24
        case .medication: return 24
        }
    }

    /// Where the starting schedule comes from, said plainly.
    var guidance: String {
        switch self {
        case .nails: return "Vets usually suggest a trim every 3 to 4 weeks, or whenever you hear clicking on the floor."
        case .teeth: return "Vets recommend brushing every day with a dog toothpaste (AVMA, VOHC). Three times a week still helps."
        case .grooming: return "Most dogs need grooming every 4 to 8 weeks, depending on the coat. Use what your groomer suggests."
        case .medication: return "Follow your vet's instructions exactly. LOKI only reminds you and keeps track of what was given."
        }
    }

    /// Schedules to pick from, in hours.
    var choices: [Int] {
        switch self {
        case .nails: return [14, 21, 28, 35, 42].map { $0 * 24 }
        case .teeth: return [1, 2, 3, 7].map { $0 * 24 }
        case .grooming: return [28, 42, 56, 84].map { $0 * 24 }
        case .medication: return [8, 12, 24, 48, 7 * 24, 14 * 24, 30 * 24, 90 * 24]
        }
    }
}

enum CareFormat {
    /// "Every day", "Twice a day", "Every 3 weeks"...
    static func every(_ hours: Int) -> String {
        switch hours {
        case 8: return "3 times a day"
        case 12: return "Twice a day"
        case 24: return "Every day"
        case 48: return "Every other day"
        default:
            if hours < 24 { return "Every \(hours) hours" }
            let days = hours / 24
            if days == 7 { return "Every week" }
            if days == 30 { return "Every month" }
            if days == 90 { return "Every 3 months" }
            if days % 7 == 0 { return "Every \(days / 7) weeks" }
            return "Every \(days) days"
        }
    }
}

/// One thing to keep up with for one dog: nail trims, brushing, grooming, or a medicine.
/// Kept on this iPhone and in the person's own iCloud.
@Model
final class CareItem {
    var id: UUID = UUID()
    var dogID: UUID = UUID()
    var kindRaw: String = "nails"
    /// The medicine's name, or a custom name.
    var name: String = ""
    /// "1 tablet", "5 ml"...
    var dose: String = ""
    var everyHours: Int = 24
    var reminds: Bool = true
    /// The time of day for reminders, in minutes after midnight (for schedules of a day or longer).
    var remindMinutes: Int = 540
    /// When this started. The first one is due right away.
    var startedAt: Date = Date()
    /// Stopped (a finished course of medicine). Kept for history.
    var paused: Bool = false
    var createdAt: Date = Date()

    init(dogID: UUID, kind: CareKind, name: String = "", dose: String = "", everyHours: Int? = nil) {
        self.id = UUID()
        self.dogID = dogID
        self.kindRaw = kind.rawValue
        self.name = name
        self.dose = dose
        self.everyHours = everyHours ?? kind.defaultHours
        self.startedAt = .now
        self.createdAt = .now
    }

    var kind: CareKind { CareKind(rawValue: kindRaw) ?? .nails }

    var title: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? kind.title : trimmed
    }
}

/// Done once: a trim, a brush, a groom, a dose given.
@Model
final class CareLog {
    var id: UUID = UUID()
    var itemID: UUID = UUID()
    var dogID: UUID = UUID()
    var date: Date = Date()
    var note: String = ""

    init(item: CareItem, date: Date = .now, note: String = "") {
        self.id = UUID()
        self.itemID = item.id
        self.dogID = item.dogID
        self.date = date
        self.note = note
    }
}

/// When things are due, worked out from the schedule and the last time it was done.
enum CareSchedule {
    /// The last time it was done.
    static func last(_ item: CareItem, in logs: [CareLog]) -> Date? {
        logs.filter { $0.itemID == item.id }.map(\.date).max()
    }

    /// When it's next due. Schedules of a day or more are due on a day (at the reminder time);
    /// shorter ones are due a set number of hours after the last dose.
    static func nextDue(_ item: CareItem, in logs: [CareLog], calendar: Calendar = .current) -> Date {
        guard let last = last(item, in: logs) else { return item.startedAt }
        if item.everyHours < 24 {
            return last.addingTimeInterval(Double(item.everyHours) * 3600)
        }
        let days = item.everyHours / 24
        let day = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: last)) ?? last
        return calendar.date(byAdding: .minute, value: item.remindMinutes, to: day) ?? day
    }

    /// Done for now: not due yet.
    static func isDone(_ item: CareItem, in logs: [CareLog], now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard last(item, in: logs) != nil else { return false }
        let due = nextDue(item, in: logs, calendar: calendar)
        if item.everyHours < 24 { return due > now }
        return calendar.startOfDay(for: due) > calendar.startOfDay(for: now)
    }

    /// Done today, for daily things ("Given at 8:05 AM").
    static func doneToday(_ item: CareItem, in logs: [CareLog], calendar: Calendar = .current) -> Date? {
        logs.filter { $0.itemID == item.id && calendar.isDateInToday($0.date) }.map(\.date).max()
    }

    /// "Done 8:05 AM", "Due today", "Overdue 2 days", "In 5 days", "Tomorrow".
    static func status(_ item: CareItem, in logs: [CareLog], now: Date = .now, calendar: Calendar = .current) -> (text: String, urgent: Bool) {
        if item.paused { return ("Stopped", false) }
        if let today = doneToday(item, in: logs, calendar: calendar), isDone(item, in: logs, now: now, calendar: calendar) {
            return ("\(item.kind.doneWord) \(today.formatted(date: .omitted, time: .shortened))", false)
        }
        let due = nextDue(item, in: logs, calendar: calendar)
        if item.everyHours < 24 {
            if due <= now { return ("Due now", true) }
            return ("Next \(due.formatted(date: .omitted, time: .shortened))", false)
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)).day ?? 0
        switch days {
        case ..<(-1): return ("Overdue \(-days) days", true)
        case -1: return ("Overdue since yesterday", true)
        case 0: return ("Due today", true)
        case 1: return ("Tomorrow", false)
        case 2...13: return ("In \(days) days", false)
        default: return (due.formatted(.dateTime.month(.abbreviated).day()), false)
        }
    }

    /// Short line for the dog's card: "Grooming in 5 days".
    static func cardText(_ item: CareItem, in logs: [CareLog], now: Date = .now, calendar: Calendar = .current) -> (text: String, urgent: Bool) {
        let title = item.title
        if item.paused { return ("\(title) stopped", false) }
        if doneToday(item, in: logs, calendar: calendar) != nil, isDone(item, in: logs, now: now, calendar: calendar) {
            return ("\(title) done today", false)
        }
        let due = nextDue(item, in: logs, calendar: calendar)
        if item.everyHours < 24 {
            return due <= now ? ("\(title) due now", true)
                : ("\(title) next at \(due.formatted(date: .omitted, time: .shortened))", false)
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)).day ?? 0
        switch days {
        case ..<0: return ("\(title) overdue", true)
        case 0: return ("\(title) due today", true)
        case 1: return ("\(title) tomorrow", false)
        case 2...13: return ("\(title) in \(days) days", false)
        default: return ("\(title) \(due.formatted(.dateTime.month(.abbreviated).day()))", false)
        }
    }
}

extension DataController {
    func careItems(for dogID: UUID? = nil) -> [CareItem] {
        let all = (try? context.fetch(FetchDescriptor<CareItem>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        guard let dogID else { return all }
        return all.filter { $0.dogID == dogID }
    }

    func careLogs() -> [CareLog] {
        (try? context.fetch(FetchDescriptor<CareLog>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
    }

    /// Marks it done now (or at a given time) and moves the reminders.
    func logCare(_ item: CareItem, at date: Date = .now, note: String = "") {
        context.insert(CareLog(item: item, date: date, note: note))
        try? context.save()
        Reminders.reschedule()
    }

    /// Takes back the latest "done", for a tap by mistake.
    func undoCare(_ item: CareItem) {
        let id = item.id
        let descriptor = FetchDescriptor<CareLog>(predicate: #Predicate { $0.itemID == id },
                                                  sortBy: [SortDescriptor(\.date, order: .reverse)])
        if let latest = try? context.fetch(descriptor).first { context.delete(latest) }
        try? context.save()
        Reminders.reschedule()
    }

    func deleteCare(_ item: CareItem) {
        let id = item.id
        let logs = (try? context.fetch(FetchDescriptor<CareLog>(predicate: #Predicate { $0.itemID == id }))) ?? []
        for log in logs { context.delete(log) }
        context.delete(item)
        try? context.save()
        Reminders.reschedule()
    }
}
