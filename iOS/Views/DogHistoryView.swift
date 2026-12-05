import SwiftUI
import SwiftData
import Charts

/// What the history chart shows.
enum HistoryMetric: String, CaseIterable, Identifiable {
    case active, walk, jog, play, pee, poop
    var id: String { rawValue }

    var title: String {
        switch self {
        case .active: return "All"
        case .walk: return "Walk"
        case .jog: return "Jog"
        case .play: return "Play"
        case .pee: return "Pee"
        case .poop: return "Poop"
        }
    }

    var kind: ActivityKind? {
        switch self {
        case .walk: return .walk
        case .jog: return .jog
        case .play: return .play
        default: return nil
        }
    }

    var bathroom: BathroomType? {
        switch self {
        case .pee: return .pee
        case .poop: return .poop
        default: return nil
        }
    }

    /// Minutes, or a count of trips.
    var isCount: Bool { bathroom != nil }
    var unit: String { isCount ? "times" : "min" }

    var color: Color {
        if let kind { return kind.color }
        return isCount ? .lokiLilac : .lokiMint
    }
}

enum HistoryRange: Int, CaseIterable, Identifiable {
    case week = 7, month = 30, quarter = 90, year = 365
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .week: return "7D"
        case .month: return "30D"
        case .quarter: return "90D"
        case .year: return "1Y"
        }
    }
    /// Bars per day for short ranges, per week for 90 days, per month for a year.
    var bucket: Calendar.Component {
        switch self {
        case .week, .month: return .day
        case .quarter: return .weekOfYear
        case .year: return .month
        }
    }
}

/// One bar in the history chart.
struct HistoryBar: Identifiable {
    let date: Date
    let series: String
    let value: Double
    var id: String { "\(date.timeIntervalSince1970)-\(series)" }
}

/// Walks, jogs, play, pees and poops over time. Made for owners and sitters:
/// "Is she peeing more than usual?" "How much does he usually walk?"
struct DogHistoryView: View {
    let dog: Dog
    @State var metric: HistoryMetric = .active
    @State private var range: HistoryRange = .week
    @State private var picked: Date?
    @Query(sort: \Activity.start) private var activities: [Activity]
    @Environment(\.dismiss) private var dismiss
    /// Shown as its own sheet (from Today), so it needs a Done button.
    var showsDone = false

    private var cal: Calendar { .current }

    private var since: Date {
        cal.date(byAdding: .day, value: -(range.rawValue - 1), to: cal.startOfDay(for: .now)) ?? .now
    }

    private var records: [ActivityRecord] {
        activities.filter { $0.dogIDs.contains(dog.id) && $0.start >= since }.map(\.record)
    }

    private func bucketStart(_ date: Date) -> Date {
        cal.dateInterval(of: range.bucket, for: date)?.start ?? cal.startOfDay(for: date)
    }

    private var buckets: [Date] {
        var out: [Date] = []
        var d = bucketStart(since)
        while d <= .now {
            out.append(d)
            guard let next = cal.date(byAdding: range.bucket, value: 1, to: d) else { break }
            d = next
        }
        return out
    }

    /// Days in a bucket that have already happened, for per-day averages.
    private func daysIn(_ start: Date) -> Double {
        guard let end = cal.date(byAdding: range.bucket, value: 1, to: start) else { return 1 }
        let from = max(start, since), to = min(end, cal.startOfDay(for: .now).addingTimeInterval(86_400))
        return max(1, (to.timeIntervalSince(from) / 86_400).rounded())
    }

    private func value(_ list: [ActivityRecord], _ metric: HistoryMetric) -> Double {
        if let type = metric.bathroom {
            return Double(list.filter { $0.kind == .bathroom && $0.bathroom == type }.count)
        }
        if let kind = metric.kind {
            return list.filter { $0.kind == kind }.reduce(0) { $0 + $1.activeSeconds } / 60
        }
        return list.filter { $0.kind.isTimed }.reduce(0) { $0 + $1.activeSeconds } / 60
    }

    /// Bars are per day, or a daily average for weekly and monthly bars, so the goal line still means something.
    private var bars: [HistoryBar] {
        let grouped = Dictionary(grouping: records) { bucketStart($0.start) }
        return buckets.flatMap { start -> [HistoryBar] in
            let list = grouped[start] ?? []
            let per = range.bucket == .day ? 1 : daysIn(start)
            if metric == .active {
                return [HistoryMetric.walk, .jog, .play].map { m in
                    HistoryBar(date: start, series: m.title, value: value(list, m) / per)
                }
            }
            return [HistoryBar(date: start, series: metric.title, value: value(list, metric) / per)]
        }
    }

    private var goal: Int {
        if let kind = metric.kind { return dog.goal(for: kind) }
        if let type = metric.bathroom { return dog.goal(for: type) }
        return dog.goalMinutes
    }

    private var totals: [Date: Double] {
        Dictionary(grouping: bars, by: \.date).mapValues { $0.reduce(0) { $0 + $1.value } }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Press and slide across to scrub through the choices.
                GlassSegmented(options: HistoryMetric.allCases, selection: $metric, title: { $0.title })
                    .accessibilityLabel("Show")
                GlassSegmented(options: HistoryRange.allCases, selection: $range, title: { $0.title }, tint: .lokiSky)
                    .accessibilityLabel("Range")

                chartCard
                statsCard
                AISummaryCard(facts: summaryFacts)
                typicalDayCard
                playNotesCard
            }
            .padding(20)
        }
        .background(GlowBackground(colors: [metric.color, .lokiSky, .lokiLilac]).ignoresSafeArea())
        .navigationTitle("\(dog.name)'s history")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsDone {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) }
            }
        }
        .onChange(of: range) { _, _ in picked = nil }
        .onChange(of: metric) { _, _ in picked = nil }
    }

    /// The numbers behind the chart, in words, for the optional AI summary.
    private var summaryFacts: String {
        let days = Double(range.rawValue)
        var lines = ["Dog: \(dog.name). Last \(range.rawValue) days."]
        for m in [HistoryMetric.walk, .jog, .play] {
            lines.append(String(format: "%@: %.0f minutes a day on average.", m.title, value(records, m) / days))
        }
        lines.append(String(format: "Pees: %.1f a day. Poops: %.1f a day.", value(records, .pee) / days, value(records, .poop) / days))
        lines.append("Daily active goal: \(dog.goalMinutes) minutes.")
        let perDay = Dictionary(grouping: records) { cal.startOfDay(for: $0.start) }.mapValues { value($0, .active) }
        lines.append("Days meeting the goal: \(perDay.values.filter { $0 >= Double(dog.goalMinutes) }.count) of \(range.rawValue).")
        lines.append("Focus: \(metric.title).")
        return lines.joined(separator: "\n")
    }

    private var unitLabel: String {
        let per = range.bucket == .day ? "" : " a day"
        return metric.isCount ? "times\(per)" : "min\(per)"
    }

    private func format(_ v: Double) -> String {
        metric.isCount && range.bucket != .day ? String(format: "%.1f", v) : "\(Int(v.rounded()))"
    }

    private var chartCard: some View {
        let totals = self.totals
        let pickedStart = picked.map(bucketStart)
        let top = max(Double(goal), totals.values.max() ?? 0, metric.isCount ? 3 : 10) * 1.15
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                if let pickedStart, let v = totals[pickedStart] {
                    Text(pickedStart.formatted(range.bucket == .month ? .dateTime.month(.wide) : .dateTime.weekday(.abbreviated).month().day()))
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(format(v)) \(unitLabel)").font(.subheadline.weight(.heavy)).foregroundStyle(metric.color)
                } else {
                    Text(range.bucket == .day ? "Per day" : "Daily average, per \(range.bucket == .month ? "month" : "week")")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Text("Touch the chart for details").font(.caption).foregroundStyle(.secondary)
                }
            }
            Chart {
                ForEach(bars) { bar in
                    BarMark(x: .value("Date", bar.date, unit: range.bucket),
                            y: .value(metric.unit, bar.value))
                        .foregroundStyle(by: .value("Activity", bar.series))
                        .cornerRadius(range == .month ? 2 : 4)
                        .opacity(pickedStart == nil || pickedStart == bar.date ? 1 : 0.35)
                }
                if goal > 0 {
                    RuleMark(y: .value("Goal", goal))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(.white.opacity(0.55))
                        .annotation(position: .top, alignment: .leading) {
                            Text("Target \(goal)").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }
                }
            }
            .chartForegroundStyleScale([
                HistoryMetric.walk.title: ActivityKind.walk.color,
                HistoryMetric.jog.title: ActivityKind.jog.color,
                HistoryMetric.play.title: ActivityKind.play.color,
                HistoryMetric.pee.title: Color.lokiLilac,
                HistoryMetric.poop.title: Color.lokiLilac
            ])
            .chartLegend(metric == .active ? .visible : .hidden)
            .chartYScale(domain: 0...top)
            .chartXSelection(value: $picked)
            .frame(height: 200)
            .noTabSwipe()
            .sensoryFeedback(.selection, trigger: pickedStart)
            .accessibilityLabel("\(metric.title) history")
            .accessibilityValue(buckets.map { "\($0.formatted(.dateTime.month().day())): \(format(totals[$0] ?? 0)) \(unitLabel)" }.joined(separator: ", "))
            if goal == 0 && metric != .active {
                Text("No target set. Add one in \(dog.name)'s profile under Daily goals.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .glassCard(radius: 28)
    }

    private var statsCard: some View {
        let days = Double(range.rawValue)
        let total = value(records, metric)
        let perDay = Dictionary(grouping: records) { cal.startOfDay(for: $0.start) }.mapValues { value($0, metric) }
        let met = goal > 0 ? perDay.values.filter { $0 >= Double(goal) }.count : 0
        return HStack(spacing: 10) {
            stat(metric.isCount ? String(format: "%.1f", total / days) : "\(Int((total / days).rounded())) min", "Daily average")
            stat(metric.isCount ? "\(Int(total))" : Format.minutes(total * 60), "Total")
            if goal > 0 {
                stat("\(met) of \(range.rawValue)", "Days on target")
            } else {
                stat("\(perDay.values.filter { $0 > 0 }.count)", "Active days")
            }
        }
    }

    /// A plain-language summary, handy for a sitter.
    private var typicalDayCard: some View {
        let days = Double(range.rawValue)
        let walks = records.filter { $0.kind == .walk }
        let hours = Dictionary(grouping: walks) { cal.component(.hour, from: $0.start) }
            .sorted { $0.value.count > $1.value.count }.prefix(3).map(\.key).sorted()
        let times = hours.map { (cal.date(bySettingHour: $0, minute: 0, second: 0, of: .now) ?? .now).formatted(date: .omitted, time: .shortened) }
        let pees = Double(records.filter { $0.bathroom == .pee }.count) / days
        let poops = Double(records.filter { $0.bathroom == .poop }.count) / days
        return VStack(alignment: .leading, spacing: 8) {
            Text("A typical day").font(.headline)
            line("figure.walk", walks.isEmpty ? "No walks logged yet." :
                    String(format: "%.1f walks a day", Double(walks.count) / days) + (times.isEmpty ? "" : ", often around \(times.joined(separator: ", "))."))
            line("drop.fill", String(format: "About %.1f pees and %.1f poops a day.", pees, poops))
            line("target", "Target: \(dog.goalMinutes) active minutes a day.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard(radius: 28)
    }

    /// What you wrote after play sessions ("fetch", "tug"), newest first, for the chosen range.
    private var playNotesCard: some View {
        let played: [ActivityRecord] = playedWithNotes
        return VStack(alignment: .leading, spacing: 8) {
            Text("What you played").font(.headline)
            if played.isEmpty {
                line("tennisball.fill", "Nothing noted yet. After a play session, tap what you played, and it shows up here.")
            } else {
                line("tennisball.fill", favoriteGames(played))
                ForEach(Array(played.prefix(6))) { record in
                    playRow(record)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard(radius: 28)
    }

    /// Play sessions in the chosen range that have a note, newest first.
    private var playedWithNotes: [ActivityRecord] {
        let withNotes: [ActivityRecord] = records.filter { record in
            guard record.kind == .play, let note = record.note else { return false }
            return !note.isEmpty
        }
        return withNotes.sorted { $0.start > $1.start }
    }

    /// "Fetch ×5, Tug ×2, Chase"
    private func favoriteGames(_ played: [ActivityRecord]) -> String {
        var counts: [String: Int] = [:]
        var names: [String: String] = [:]
        for record in played {
            let name: String = record.note ?? ""
            let key = name.lowercased()
            counts[key, default: 0] += 1
            if names[key] == nil { names[key] = name }
        }
        let keys: [String] = counts.keys.sorted { a, b in
            let ca = counts[a] ?? 0, cb = counts[b] ?? 0
            return ca == cb ? a < b : ca > cb
        }
        var parts: [String] = []
        for key in keys.prefix(4) {
            let name = names[key] ?? key
            let count = counts[key] ?? 0
            parts.append(count > 1 ? "\(name) ×\(count)" : name)
        }
        return parts.joined(separator: ", ")
    }

    private func playRow(_ record: ActivityRecord) -> some View {
        HStack {
            Text(record.note ?? "").font(.subheadline)
            Spacer()
            Text(record.start.formatted(.dateTime.weekday(.abbreviated).month().day()))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.headline.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .glassCard(radius: 18)
        .accessibilityElement(children: .combine)
    }
}

/// A small 7-day preview for the profile page that opens the full history.
struct HistoryPreview: View {
    let dog: Dog
    @Query(sort: \Activity.start) private var activities: [Activity]

    var body: some View {
        let cal = Calendar.current
        let days: [DayMinutes] = (0..<7).reversed().compactMap { offset in
            guard let d = cal.date(byAdding: .day, value: -offset, to: .now) else { return nil }
            let records = activities.filter { $0.dogIDs.contains(dog.id) }.map(\.record)
            return DayMinutes(date: cal.startOfDay(for: d), minutes: RewardEngine.minutes(on: d, in: records))
        }
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("History").font(.headline)
                Text("Walks, play, pees and poops").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Chart(days) { day in
                BarMark(x: .value("Day", day.date, unit: .day), y: .value("Minutes", day.minutes))
                    .foregroundStyle(day.minutes >= dog.goalMinutes ? Color.lokiMint : Color.lokiMint.opacity(0.45))
                    .cornerRadius(2)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: 0...Double(max(dog.goalMinutes, days.map(\.minutes).max() ?? 0, 1)))
            .frame(width: 90, height: 34)
            .accessibilityHidden(true)
        }
    }
}
