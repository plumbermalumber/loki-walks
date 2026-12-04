import SwiftUI
import WidgetKit
import AppIntents

// LOKI's colors, copied here because the widget can't see the app's theme file.
private enum Palette {
    static let lilac = Color(red: 210 / 255, green: 188 / 255, blue: 1)
    static let coral = Color(red: 1, green: 0.55, blue: 0.5)
    static let mint = Color(red: 143 / 255, green: 227 / 255, blue: 190 / 255)
    static let gold = Color(red: 233 / 255, green: 201 / 255, blue: 135 / 255)
    static let night = Color(red: 0.07, green: 0.07, blue: 0.1)
}

struct LokiEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct LokiProvider: TimelineProvider {
    func placeholder(in context: Context) -> LokiEntry {
        var snap = WidgetSnapshot()
        snap.dogName = "Loki"
        snap.lastPee = .now.addingTimeInterval(-3600)
        snap.lastPoop = .now.addingTimeInterval(-5 * 3600)
        snap.moodEmoji = "😄"; snap.moodTitle = "Happy"; snap.moodRaw = "happy"; snap.moodAt = .now
        return LokiEntry(date: .now, snapshot: snap)
    }

    func getSnapshot(in context: Context, completion: @escaping (LokiEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : LokiEntry(date: .now, snapshot: WidgetBridge.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LokiEntry>) -> Void) {
        // The "ago" text counts by itself. A fresh entry each hour, and at midnight so "today" resets.
        let now = Date()
        let midnight = Calendar.current.startOfDay(for: now.addingTimeInterval(86_400))
        let next = min(now.addingTimeInterval(3600), midnight)
        completion(Timeline(entries: [LokiEntry(date: now, snapshot: WidgetBridge.load())], policy: .after(next)))
    }
}

// MARK: Pee and poop

/// When the dog last peed and pooped, with buttons to log one.
struct PottyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "loki.potty", provider: LokiProvider()) { entry in
            PottyWidgetView(entry: entry)
                .containerBackground(for: .widget) { Palette.night }
        }
        .configurationDisplayName("Pee and poop")
        .description("When your dog last went, with buttons to log a pee or poop.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct PottyWidgetView: View {
    let entry: LokiEntry
    @Environment(\.widgetFamily) private var family

    private var snap: WidgetSnapshot { entry.snapshot }

    var body: some View {
        if snap.dogName.isEmpty {
            Text("Add a dog in LOKI").font(.headline).foregroundStyle(.white)
        } else if family == .systemSmall {
            VStack(alignment: .leading, spacing: 6) {
                Text(snap.dogName).font(.caption.weight(.bold)).foregroundStyle(Palette.lilac).lineLimit(1)
                line("drop.fill", snap.lastPee, compact: true)
                line("circle.fill", snap.lastPoop, compact: true)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    logButton("pee", "drop.fill", "Pee")
                    logButton("poop", "circle.fill", "Poop")
                }
            }
            .foregroundStyle(.white)
        } else {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(snap.dogName).font(.headline).foregroundStyle(Palette.lilac).lineLimit(1)
                    line("drop.fill", snap.lastPee, compact: false, label: "Pee", today: snap.peesToday)
                    line("circle.fill", snap.lastPoop, compact: false, label: "Poop", today: snap.poopsToday)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 8) {
                    logButton("pee", "drop.fill", "Pee")
                    logButton("poop", "circle.fill", "Poop")
                }
                .frame(width: 104)
            }
            .foregroundStyle(.white)
        }
    }

    @ViewBuilder
    private func line(_ symbol: String, _ date: Date?, compact: Bool, label: String = "", today: Int = 0) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).font(.caption).foregroundStyle(Palette.lilac)
            VStack(alignment: .leading, spacing: 0) {
                if let date {
                    Text("\(Text(date, style: .relative)) ago")
                        .font(compact ? .subheadline.weight(.heavy) : .title3.weight(.heavy))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .monospacedDigit()
                } else {
                    Text("Not yet").font(compact ? .subheadline.weight(.heavy) : .title3.weight(.heavy))
                }
                if !compact {
                    Text("\(label) · \(today) today").font(.caption).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }

    private func logButton(_ type: String, _ symbol: String, _ title: String) -> some View {
        Button(intent: LiveBathroomIntent(type: type)) {
            Group {
                if family == .systemSmall {
                    Image(systemName: symbol)
                } else {
                    Label(title, systemImage: symbol)
                }
            }
                .font(.caption.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .foregroundStyle(Palette.lilac)
                .background(Palette.lilac.opacity(0.2), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log a \(type)")
    }
}

// MARK: Mood

/// Today's mood, with emoji buttons to log one.
struct MoodWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "loki.mood", provider: LokiProvider()) { entry in
            MoodWidgetView(entry: entry)
                .containerBackground(for: .widget) { Palette.night }
        }
        .configurationDisplayName("Mood")
        .description("Log how your dog seems with one tap.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct MoodWidgetView: View {
    let entry: LokiEntry
    @Environment(\.widgetFamily) private var family

    private var snap: WidgetSnapshot { entry.snapshot }

    var body: some View {
        if snap.dogName.isEmpty {
            Text("Add a dog in LOKI").font(.headline).foregroundStyle(.white)
        } else if family == .systemSmall {
            VStack(alignment: .leading, spacing: 6) {
                MoodHeader(snap: snap, compact: true)
                MoodGrid(snap: snap, columns: 2, faces: Array(WidgetMoods.all.prefix(4)))
            }
            .foregroundStyle(.white)
        } else {
            HStack(spacing: 12) {
                // Today's mood, big, on the left.
                VStack(alignment: .leading, spacing: 4) {
                    Text(MoodHeader.loggedToday(snap) ? snap.moodEmoji : "🐶").font(.system(size: 46))
                    Text(snap.dogName).font(.caption.weight(.bold)).foregroundStyle(Palette.coral).lineLimit(1)
                    Text(MoodHeader.loggedToday(snap) ? snap.moodTitle : "How's the mood?")
                        .font(.headline).lineLimit(2).minimumScaleFactor(0.7)
                }
                .frame(width: 96, alignment: .leading)
                MoodGrid(snap: snap, columns: 4, faces: WidgetMoods.all)
            }
            .foregroundStyle(.white)
        }
    }
}

/// The dog's name and today's mood in one line.
private struct MoodHeader: View {
    let snap: WidgetSnapshot
    var compact = false

    static func loggedToday(_ snap: WidgetSnapshot) -> Bool {
        snap.moodAt.map { Calendar.current.isDateInToday($0) } ?? false
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(Self.loggedToday(snap) ? snap.moodEmoji : "🐶").font(compact ? .body : .title3)
            VStack(alignment: .leading, spacing: 0) {
                Text(snap.dogName).font(.caption2.weight(.bold)).foregroundStyle(Palette.coral).lineLimit(1)
                Text(Self.loggedToday(snap) ? snap.moodTitle : "Mood?")
                    .font(.caption.weight(.heavy)).lineLimit(1)
            }
        }
    }
}

/// Emoji buttons in a grid that fills whatever space is left. Today's pick is highlighted.
private struct MoodGrid: View {
    let snap: WidgetSnapshot
    let columns: Int
    let faces: [WidgetMoods.Face]

    private var rows: [[WidgetMoods.Face]] {
        stride(from: 0, to: faces.count, by: columns).map { Array(faces[$0..<min($0 + columns, faces.count)]) }
    }

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.raw) { face in
                        let picked = MoodHeader.loggedToday(snap) && snap.moodRaw == face.raw
                        Button(intent: WidgetMoodIntent(mood: face.raw)) {
                            Text(face.emoji)
                                .font(.system(size: 26))
                                .minimumScaleFactor(0.6)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(picked ? Palette.coral.opacity(0.45) : Color.white.opacity(0.1),
                                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Log \(face.title.lowercased())")
                    }
                    // Keeps a short last row the same tile size as the others.
                    if row.count < columns {
                        ForEach(0..<(columns - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
                    }
                }
            }
        }
    }
}

/// A big tap target that shows when the last pee or poop was, and logs another.
private struct PottyTile: View {
    let type: String
    let last: Date?
    let today: Int
    var large = false

    var body: some View {
        Button(intent: LiveBathroomIntent(type: type)) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: type == "pee" ? "drop.fill" : "circle.fill")
                    Text(type == "pee" ? "Pee" : "Poop")
                    Spacer(minLength: 0)
                    Image(systemName: "plus")
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(Palette.lilac)
                Spacer(minLength: 0)
                Group {
                    if let last { Text("\(Text(last, style: .relative)) ago") } else { Text("Not yet") }
                }
                .font(large ? .title3.weight(.heavy) : .subheadline.weight(.heavy))
                .lineLimit(1).minimumScaleFactor(0.6)
                Text("\(today) today").font(.caption2).foregroundStyle(.white.opacity(0.6))
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Palette.lilac.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log a \(type)")
    }
}

// MARK: All in one

/// Pee, poop and mood together: when your dog last went, plus buttons for all of it.
struct AllInOneWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "loki.all", provider: LokiProvider()) { entry in
            AllInOneView(entry: entry)
                .containerBackground(for: .widget) { Palette.night }
        }
        .configurationDisplayName("Pee, poop and mood")
        .description("Everything in one: last pee and poop, and one-tap buttons for pee, poop and mood.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

private struct AllInOneView: View {
    let entry: LokiEntry
    @Environment(\.widgetFamily) private var family

    private var snap: WidgetSnapshot { entry.snapshot }

    var body: some View {
        if snap.dogName.isEmpty {
            Text("Add a dog in LOKI").font(.headline).foregroundStyle(.white)
        } else if family == .systemLarge {
            VStack(alignment: .leading, spacing: 10) {
                MoodHeader(snap: snap)
                HStack(spacing: 8) {
                    PottyTile(type: "pee", last: snap.lastPee, today: snap.peesToday, large: true)
                    PottyTile(type: "poop", last: snap.lastPoop, today: snap.poopsToday, large: true)
                }
                .frame(maxHeight: .infinity)
                MoodGrid(snap: snap, columns: 4, faces: WidgetMoods.all)
                    .frame(maxHeight: .infinity)
            }
            .foregroundStyle(.white)
        } else {
            // Medium: pee and poop on the left, moods on the right.
            HStack(spacing: 10) {
                VStack(spacing: 6) {
                    PottyTile(type: "pee", last: snap.lastPee, today: snap.peesToday)
                    PottyTile(type: "poop", last: snap.lastPoop, today: snap.poopsToday)
                }
                .frame(width: 128)
                MoodGrid(snap: snap, columns: 4, faces: WidgetMoods.all)
            }
            .foregroundStyle(.white)
        }
    }
}
