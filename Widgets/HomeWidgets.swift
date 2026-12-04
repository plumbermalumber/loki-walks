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
    private var loggedToday: Bool { snap.moodAt.map { Calendar.current.isDateInToday($0) } ?? false }

    var body: some View {
        if snap.dogName.isEmpty {
            Text("Add a dog in LOKI").font(.headline).foregroundStyle(.white)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(loggedToday ? snap.moodEmoji : "🐶").font(.title3)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(snap.dogName).font(.caption.weight(.bold)).foregroundStyle(Palette.coral).lineLimit(1)
                        Text(loggedToday ? snap.moodTitle : "How's the mood?")
                            .font(.subheadline.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                Spacer(minLength: 0)
                if family == .systemSmall {
                    let faces = Array(WidgetMoods.all.prefix(4))
                    Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                        GridRow { face(faces[0]); face(faces[1]) }
                        GridRow { face(faces[2]); face(faces[3]) }
                    }
                } else {
                    HStack(spacing: 4) {
                        ForEach(WidgetMoods.all, id: \.raw) { face($0) }
                    }
                }
            }
            .foregroundStyle(.white)
        }
    }

    private func face(_ face: WidgetMoods.Face) -> some View {
        let picked = loggedToday && snap.moodRaw == face.raw
        return Button(intent: WidgetMoodIntent(mood: face.raw)) {
            Text(face.emoji)
                .font(.system(size: family == .systemSmall ? 22 : 26))
                .frame(maxWidth: .infinity)
                .frame(height: family == .systemSmall ? 34 : 44)
                .background((picked ? Palette.coral.opacity(0.45) : Color.white.opacity(0.1)), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(face.title.lowercased())")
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
    private var large: Bool { family == .systemLarge }
    private var loggedToday: Bool { snap.moodAt.map { Calendar.current.isDateInToday($0) } ?? false }

    var body: some View {
        if snap.dogName.isEmpty {
            Text("Add a dog in LOKI").font(.headline).foregroundStyle(.white)
        } else {
            VStack(alignment: .leading, spacing: large ? 14 : 8) {
                HStack(spacing: 6) {
                    Text(snap.dogName).font(large ? .title3.weight(.heavy) : .headline).foregroundStyle(Palette.lilac)
                    Spacer(minLength: 0)
                    if loggedToday {
                        Text("\(snap.moodEmoji) \(snap.moodTitle)").font(.caption.weight(.bold)).foregroundStyle(Palette.coral)
                    }
                }
                HStack(spacing: 8) {
                    potty("pee", "drop.fill", "Pee", snap.lastPee, snap.peesToday)
                    potty("poop", "circle.fill", "Poop", snap.lastPoop, snap.poopsToday)
                }
                if large {
                    Text(loggedToday ? "Mood today" : "How's the mood?")
                        .font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.7))
                        .padding(.top, 4)
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    ForEach(WidgetMoods.all, id: \.raw) { face($0) }
                }
            }
            .foregroundStyle(.white)
        }
    }

    /// One button per type that also shows how long ago it was. Tap it to log another.
    private func potty(_ type: String, _ symbol: String, _ title: String, _ last: Date?, _ today: Int) -> some View {
        Button(intent: LiveBathroomIntent(type: type)) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: symbol)
                    Text(title)
                    Spacer(minLength: 0)
                    Image(systemName: "plus.circle.fill")
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(Palette.lilac)
                Group {
                    if let last { Text("\(Text(last, style: .relative)) ago") } else { Text("Not yet") }
                }
                .font(large ? .headline.weight(.heavy) : .subheadline.weight(.heavy))
                .lineLimit(1).minimumScaleFactor(0.6)
                if large {
                    Text("\(today) today").font(.caption).foregroundStyle(.white.opacity(0.6))
                }
            }
            .padding(.horizontal, 10).padding(.vertical, large ? 12 : 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.lilac.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log a \(type)")
    }

    private func face(_ face: WidgetMoods.Face) -> some View {
        let picked = loggedToday && snap.moodRaw == face.raw
        return Button(intent: WidgetMoodIntent(mood: face.raw)) {
            Text(face.emoji)
                .font(.system(size: large ? 28 : 22))
                .frame(maxWidth: .infinity)
                .frame(height: large ? 52 : 36)
                .background((picked ? Palette.coral.opacity(0.45) : Color.white.opacity(0.1)),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(face.title.lowercased())")
    }
}
