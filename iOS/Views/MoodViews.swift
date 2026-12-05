import SwiftUI
import SwiftData
import Charts

/// The Today card: tap a mood to log it, see today's and the last week's at a glance.
struct MoodCard: View {
    let dog: Dog
    var onOpen: () -> Void

    @Query(sort: \MoodEntry.date, order: .reverse) private var all: [MoodEntry]
    @Environment(\.modelContext) private var context
    @State private var justLogged: DogMood?

    private var entries: [MoodEntry] { all.filter { $0.dogID == dog.id } }
    private var latestToday: MoodEntry? { entries.first { Calendar.current.isDateInToday($0.date) } }

    /// The most common mood for each of the last 7 days, oldest first. Nil for a day with none.
    private var week: [(day: Date, mood: DogMood?)] {
        let cal = Calendar.current
        return (0..<7).reversed().map { back in
            let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -back, to: .now) ?? .now)
            let moods = entries.filter { cal.isDate($0.date, inSameDayAs: day) }.map(\.mood)
            return (day, MoodStats.typical(moods))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                // The end of a swipe between tabs is not a tap here.
                guard !TabSwipe.recentlySwiped else { return }
                onOpen()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill").accessibilityHidden(true)
                    Text("Mood").font(.subheadline.weight(.bold))
                    Spacer(minLength: 0)
                    Image(systemName: "chart.xyaxis.line").font(.caption).foregroundStyle(.secondary)
                }
                .foregroundStyle(Color.lokiCoral)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Mood history")

            HStack(alignment: .center, spacing: 12) {
                if let today = latestToday {
                    Text(today.mood.emoji)
                        .font(.system(size: 30))
                        .frame(width: 38)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(today.mood.title).font(.title3.weight(.heavy))
                        Text(today.date.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text("How's \(dog.name) feeling?").font(.title3.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                weekStrip
            }

            HStack(spacing: 0) {
                ForEach(DogMood.allCases) { mood in
                    Button {
                        guard !TabSwipe.recentlySwiped else { return }
                        log(mood)
                    } label: {
                        VStack(spacing: 4) {
                            Text(mood.emoji)
                                .font(.system(size: 22))
                                .frame(width: 42, height: 42)
                                .background(Circle().fill(latestToday?.mood == mood ? mood.color.opacity(0.85) : mood.color.opacity(0.14)))
                                .scaleEffect(justLogged == mood ? 1.12 : 1)
                                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: justLogged)
                            Text(mood.title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Log \(mood.title.lowercased())")
                }
            }
            .sensoryFeedback(.success, trigger: justLogged)
        }
        .padding(16)
        .glassCard(radius: 24)
    }

    private var weekStrip: some View {
        HStack(spacing: 4) {
            ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                Circle()
                    .fill(day.mood?.color ?? Color.white.opacity(0.1))
                    .frame(width: 9, height: 9)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last 7 days: " + week.map { $0.mood?.title ?? "none" }.joined(separator: ", "))
    }

    private func log(_ mood: DogMood) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
            context.insert(MoodEntry(dogID: dog.id, mood: mood))
            DataController.shared.save()
        }
        justLogged = mood
    }
}

enum MoodStats {
    /// The most common mood; ties go to the lower score, so a rough day isn't hidden.
    static func typical(_ moods: [DogMood]) -> DogMood? {
        guard !moods.isEmpty else { return nil }
        let counts = Dictionary(grouping: moods, by: { $0 }).mapValues(\.count)
        return counts.max { a, b in a.value == b.value ? a.key.score > b.key.score : a.value < b.value }?.key
    }
}

private struct MoodDay: Identifiable {
    let day: Date
    let score: Double
    let mood: DogMood
    var id: Date { day }
}

/// Mood over time: a line of each day's average, the mix of moods, a plain finding about
/// activity and mood, and every entry. All plain math on this iPhone, no AI.
struct MoodHistoryView: View {
    let dog: Dog
    var showsDone = false

    @Query(sort: \MoodEntry.date, order: .reverse) private var all: [MoodEntry]
    @Query(sort: \Activity.start, order: .reverse) private var activities: [Activity]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var days = 30
    @State private var adding = false

    private var entries: [MoodEntry] {
        let since = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        return all.filter { $0.dogID == dog.id && $0.date >= since }
    }

    private var daily: [MoodDay] {
        let cal = Calendar.current
        let groups = Dictionary(grouping: entries) { cal.startOfDay(for: $0.date) }
        return groups.compactMap { day, list in
            guard let typical = MoodStats.typical(list.map(\.mood)) else { return nil }
            let avg = list.map(\.mood.score).reduce(0, +) / Double(list.count)
            return MoodDay(day: day, score: avg, mood: typical)
        }
        .sorted { $0.day < $1.day }
    }

    /// Compares mood on days the activity goal was met with days it wasn't. Needs 3+ of each.
    private var finding: String? {
        let records = activities.filter { $0.dogIDs.contains(dog.id) }.map(\.record)
        var met: [Double] = [], missed: [Double] = []
        for day in daily {
            let minutes = RewardEngine.minutes(on: day.day, in: records)
            if minutes >= dog.goalMinutes { met.append(day.score) } else { missed.append(day.score) }
        }
        guard met.count >= 3, missed.count >= 3 else { return nil }
        let a = met.reduce(0, +) / Double(met.count)
        let b = missed.reduce(0, +) / Double(missed.count)
        if a - b >= 0.4 { return "\(dog.name) tends to be in a better mood on days with \(dog.goalMinutes)+ active minutes." }
        if b - a >= 0.4 { return "\(dog.name)'s mood is a little lower on big activity days. Maybe tired legs?" }
        return "\(dog.name)'s mood looks about the same whether or not the activity goal is met."
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GlassSegmented(options: [7, 30, 90, 365], selection: $days, title: { $0 == 365 ? "Year" : "\($0) days" }, tint: .lokiCoral)

                chartCard
                mixCard
                if let finding {
                    Label(finding, systemImage: "lightbulb.fill")
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .glassCard(radius: 22)
                }
                entriesCard
                Text("Moods are what you notice, not a diagnosis. If \(dog.name) seems unwell for more than a day or two, check in with your vet.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(16)
            .padding(.bottom, 24)
            .animation(.snappy, value: days)
        }
        .background(GlowBackground(colors: [.lokiCoral, .lokiPeach, .lokiLilac]))
        .navigationTitle("\(dog.name)'s mood")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add a mood with a note")
            }
            if showsDone {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) }
            }
        }
        .sheet(isPresented: $adding) {
            NavigationStack { MoodAddView(dog: dog) }.presentationDetents([.medium, .large])
        }
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Over time", systemImage: "chart.xyaxis.line").font(.headline).foregroundStyle(Color.lokiCoral)
            if daily.count < 2 {
                Text(daily.isEmpty ? "No moods logged in this range yet. Tap a mood on Today, or say \"Siri, log a happy mood in LOKI\"."
                                   : "One more day of moods and the line appears.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
            } else {
                Chart {
                    ForEach(daily) { day in
                        AreaMark(x: .value("Day", day.day, unit: .day), yStart: .value("Base", 1), yEnd: .value("Mood", day.score))
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(LinearGradient(colors: [Color.lokiCoral.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Day", day.day, unit: .day), y: .value("Mood", day.score))
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(Color.lokiCoral)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        PointMark(x: .value("Day", day.day, unit: .day), y: .value("Mood", day.score))
                            .foregroundStyle(day.mood.color)
                            .symbolSize(days > 90 ? 18 : 60)
                    }
                }
                .chartYScale(domain: 0.6...5.4)
                .chartYAxis {
                    AxisMarks(position: .leading, values: [1, 3, 5]) { value in
                        AxisGridLine().foregroundStyle(.white.opacity(0.08))
                        AxisValueLabel {
                            switch value.as(Double.self) ?? 0 {
                            case 5: Text("Great")
                            case 3: Text("Okay")
                            default: Text("Low")
                            }
                        }
                    }
                }
                .frame(height: 190)
                .accessibilityLabel("Mood over the last \(days) days")
                .accessibilityValue(daily.map { "\($0.day.formatted(date: .abbreviated, time: .omitted)) \($0.mood.title)" }.joined(separator: ", "))
            }
        }
        .padding(16)
        .glassCard(radius: 22)
    }

    private var mixCard: some View {
        let counts = Dictionary(grouping: entries, by: \.mood).mapValues(\.count)
        let total = max(1, entries.count)
        return VStack(alignment: .leading, spacing: 10) {
            Label("The mix", systemImage: "circle.grid.2x2.fill").font(.headline).foregroundStyle(Color.lokiPeach)
            if entries.isEmpty {
                Text("Nothing yet.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(DogMood.allCases.filter { counts[$0] != nil }) { mood in
                    let n = counts[mood] ?? 0
                    HStack(spacing: 10) {
                        Text(mood.emoji).frame(width: 24)
                        Text(mood.title).font(.subheadline.weight(.semibold)).frame(width: 74, alignment: .leading)
                        GeometryReader { geo in
                            Capsule().fill(mood.color.opacity(0.85))
                                .frame(width: max(8, geo.size.width * Double(n) / Double(total)))
                        }
                        .frame(height: 10)
                        Text("\(n)").font(.subheadline.weight(.bold)).monospacedDigit().frame(width: 30, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(16)
        .glassCard(radius: 22)
    }

    private var entriesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Every check-in", systemImage: "list.bullet").font(.headline).foregroundStyle(Color.lokiLilac)
            if entries.isEmpty {
                Text("Nothing yet.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(entries.prefix(60)) { entry in
                SwipeDeleteRow {
                    context.delete(entry)
                    DataController.shared.save()
                } content: {
                    HStack(alignment: .top, spacing: 10) {
                        Text(entry.mood.emoji).font(.title3).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.mood.title).font(.subheadline.weight(.bold))
                            if !entry.note.isEmpty { Text(entry.note).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 4)
                        Text(entry.date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.001))
                }
            }
        }
        .padding(16)
        .glassCard(radius: 22)
    }
}

/// Log a mood with a note, or for an earlier time.
struct MoodAddView: View {
    let dog: Dog
    @Environment(\.dismiss) private var dismiss
    @State private var mood: DogMood = .happy
    @State private var note = ""
    @State private var date = Date()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 10) {
                    ForEach(DogMood.allCases) { m in
                        Button { mood = m } label: {
                            VStack(spacing: 4) {
                                Text(m.emoji).font(.system(size: 26))
                                    .frame(width: 52, height: 52)
                                    .background(Circle().fill(mood == m ? m.color.opacity(0.85) : m.color.opacity(0.14)))
                                Text(m.title).font(.caption.weight(.semibold))
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(mood == m ? .isSelected : [])
                    }
                }
                TextField("What did you notice? (optional)", text: $note, axis: .vertical)
                    .lineLimit(2...5)
                    .padding(12)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                DatePicker("When", selection: $date, in: ...Date())
            }
            .padding(16)
        }
        .background(GlowBackground(colors: [mood.color, .lokiLilac, .clear]))
        .navigationTitle("How's \(dog.name)?")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: mood)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    DataController.shared.logMood(mood, dogIDs: [dog.id], note: note.trimmingCharacters(in: .whitespacesAndNewlines), date: date)
                    dismiss()
                }
                .fontWeight(.bold)
            }
        }
    }
}
