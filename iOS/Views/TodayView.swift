import SwiftUI
import SwiftData
import Charts

struct TodayView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Query(sort: \Activity.start, order: .reverse) private var activities: [Activity]
    @AppStorage(Selection.key) private var selectedID = ""
    @Environment(WorkoutImporter.self) private var importer
    @State private var showingAdd = false
    @State private var showingStart = false
    @State private var showingTracking = PhoneTracker.shared.isActive
    @State private var tracker = PhoneTracker.shared
    @State private var editingNote: Activity?
    @State private var appeared = false
    @AppStorage(Units.key) private var metric = false

    private var dog: Dog? { currentDog(dogs, selectedID: selectedID) }

    private var dogRecords: [ActivityRecord] {
        guard let dog else { return [] }
        return activities.filter { $0.dogIDs.contains(dog.id) }.map(\.record)
    }

    private var todayActivities: [Activity] {
        guard let dog else { return [] }
        return activities.filter { $0.dogIDs.contains(dog.id) && Calendar.current.isDateInToday($0.start) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                GlowBackground(colors: [.lokiMint, .lokiSky, .lokiPeach])
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header
                        if let dog {
                            Button { showingStart = true } label: {
                                Label("Start a walk", systemImage: "play.fill")
                            }
                            .buttonStyle(TintedButtonStyle())
                            ForEach(importer.candidates) { candidate in
                                ImportCard(candidate: candidate, dogs: dogs, defaultDog: dog)
                            }
                            if let card = birthdayCard(dog) { card }
                            heroCard(dog)
                            weekCard(dog)
                            logCard
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAdd = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add an activity by hand")
                }
            }
            .sheet(isPresented: $showingAdd) {
                NavigationStack { AddActivityView(preselected: dog) }
            }
            .sheet(isPresented: $showingStart) {
                NavigationStack { StartTrackingView { showingTracking = true } }
            }
            .sheet(item: $editingNote) { activity in
                NavigationStack { PlayNoteView(activity: activity) }
                    .presentationDetents([.medium])
            }
            .fullScreenCover(isPresented: $showingTracking) {
                TrackingFlowView { showingTracking = false }
            }
            // A walk started by Siri opens the live screen too.
            .onChange(of: tracker.isActive) { _, active in if active { showingTracking = true } }
            .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { appeared = true } }
        }
    }

    private func birthdayCard(_ dog: Dog) -> AnyView? {
        guard let birthday = dog.birthday else { return nil }
        let cal = Calendar.current
        let b = cal.dateComponents([.month, .day], from: birthday)
        let t = cal.dateComponents([.month, .day], from: .now)
        guard b.month == t.month, b.day == t.day else { return nil }
        let years = cal.dateComponents([.year], from: birthday, to: .now).year ?? 0
        let cake = Image(systemName: "birthday.cake.fill")
            .font(.title)
            .foregroundStyle(Color.lokiButter)
        return AnyView(
            HStack(spacing: 14) {
                Group {
                    // A repeating bounce needs iOS 18; iOS 17 gets a repeating pulse instead.
                    if #available(iOS 18.0, *) {
                        cake.symbolEffect(.bounce, options: .repeating.speed(0.5))
                    } else {
                        cake.symbolEffect(.pulse, options: .repeating.speed(0.5))
                    }
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Happy birthday, \(dog.name)!").font(.headline)
                    Text(years > 0 ? "\(years) today. Extra sniffs are mandatory." : "Extra sniffs are mandatory.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(16)
            .glassCard(radius: 24)
        )
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text("LOKI").font(.caption.weight(.heavy)).tracking(3)
                Text(Date.now, format: .dateTime.weekday(.wide).month().day())
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Text(dog.map { "\($0.name)'s day" } ?? "Today")
                    .font(.largeTitle.weight(.heavy))
            }
            Spacer()
            if dogs.count > 1 {
                Menu {
                    ForEach(dogs) { d in
                        Button(d.name) { selectedID = d.id.uuidString }
                    }
                } label: {
                    Label(dog?.name ?? "Dog", systemImage: "pawprint.fill")
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .glassCard(radius: 18)
                }
                .accessibilityLabel("Switch dog")
            }
        }
        .padding(.top, 8)
    }

    private func heroCard(_ dog: Dog) -> some View {
        let today = RewardEngine.minutes(on: .now, in: dogRecords)
        let byKind = Dictionary(grouping: todayActivities.filter { $0.kind.isTimed }, by: \.kind)
            .mapValues { $0.reduce(0.0) { $0 + $1.activeSeconds } / 60 }
        let bathroomCount = todayActivities.filter { $0.kind == .bathroom }.count
        let total = max(1, byKind.values.reduce(0, +))

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(today)").font(.system(size: 56, weight: .heavy)).contentTransition(.numericText())
                Text("/ \(dog.goalMinutes) min active").font(.headline).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Text(Quips.progress(minutes: today, goal: dog.goalMinutes))
                .font(.subheadline.weight(.semibold)).foregroundStyle(Color.lokiMint)
            GeometryReader { geo in
                HStack(spacing: 3) {
                    ForEach([ActivityKind.walk, .jog, .play], id: \.self) { kind in
                        let minutes = byKind[kind] ?? 0
                        if minutes > 0 {
                            Capsule().fill(kind.color)
                                .frame(width: max(6, geo.size.width * minutes / total))
                        }
                    }
                    if byKind.isEmpty { Capsule().fill(.white.opacity(0.1)) }
                }
            }
            .frame(height: 12)
            .accessibilityHidden(true)
            HStack {
                ForEach([ActivityKind.walk, .jog, .play], id: \.self) { kind in
                    legend(kind.title, "\(Int((byKind[kind] ?? 0).rounded()))m", kind.color)
                }
                legend("Bathroom", "\(bathroomCount)×", .lokiLilac)
            }
        }
        .padding(20)
        .glassCard(radius: 28)
    }

    private func legend(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.bold)).foregroundStyle(color)
            Text(value).font(.subheadline.weight(.bold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func weekCard(_ dog: Dog) -> some View {
        let cal = Calendar.current
        let days: [DayMinutes] = (0..<7).reversed().compactMap { offset in
            guard let d = cal.date(byAdding: .day, value: -offset, to: .now) else { return nil }
            return DayMinutes(date: d, minutes: RewardEngine.minutes(on: d, in: dogRecords))
        }
        let avg = days.isEmpty ? 0 : days.reduce(0) { $0 + $1.minutes } / days.count
        let met = days.filter { $0.minutes >= dog.goalMinutes }.count

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("This week").font(.headline)
                Spacer()
                Text("Avg \(avg) min · \(met) of 7 goals").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            Chart {
                ForEach(days) { day in
                    BarMark(x: .value("Day", day.date, unit: .day), y: .value("Minutes", day.minutes))
                        .foregroundStyle(day.minutes >= dog.goalMinutes ? Color.lokiMint : Color.lokiMint.opacity(0.35))
                        .cornerRadius(6)
                }
                RuleMark(y: .value("Goal", dog.goalMinutes))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
            .chartYAxis(.hidden)
            .frame(height: 120)
        }
        .padding(18)
        .glassCard(radius: 28)
    }

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Today's log").font(.headline).padding(.bottom, 6)
            if todayActivities.isEmpty {
                Text("Nothing yet. Start something on your watch, or tap + if you forgot.")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 8)
            }
            ForEach(todayActivities) { activity in
                ActivityRow(activity: activity, metric: metric)
                    .contentShape(Rectangle())
                    .onTapGesture { if activity.kind == .play { editingNote = activity } }
                    .accessibilityAction(named: "Add what you played") { if activity.kind == .play { editingNote = activity } }
                    .contextMenu {
                        Button(role: .destructive) { DataController.shared.delete(activity) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                if activity.id != todayActivities.last?.id { Divider().overlay(.white.opacity(0.08)) }
            }
        }
        .padding(18)
        .glassCard(radius: 28)
    }
}

struct DayMinutes: Identifiable {
    let date: Date
    let minutes: Int
    var id: Date { date }
}

struct ActivityRow: View {
    let activity: Activity
    var metric = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: activity.kind.symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(activity.kind.color)
                .frame(width: 36, height: 36)
                .background(activity.kind.color.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.bold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(activity.start, format: .dateTime.hour().minute())
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        if activity.kind == .play, let note = activity.note { return note.prefix(1).uppercased() + note.dropFirst() }
        return activity.kind.title
    }

    private var detail: String {
        if activity.kind == .bathroom {
            return activity.record.bathroom?.title ?? "Bathroom"
        }
        var parts = [Format.minutes(activity.activeSeconds)]
        if activity.kind.tracksDistance, activity.distanceMeters > 0 { parts.append(Format.distance(activity.distanceMeters, metric: metric)) }
        if let walker = activity.walker { parts.append("by \(walker)") }
        if activity.record.source == .workoutApp { parts.append("from Workout app") }
        if activity.record.source == .phone { parts.append("iPhone") }
        if activity.kind == .play, activity.note == nil { parts.append("tap to add what you played") }
        return parts.joined(separator: " · ")
    }
}

/// "Was your dog with you?" for a walk recorded by another app.
struct ImportCard: View {
    let candidate: WorkoutImporter.Candidate
    let dogs: [Dog]
    let defaultDog: Dog
    @Environment(WorkoutImporter.self) private var importer
    @AppStorage(Units.key) private var metric = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("FROM YOUR WORKOUT APP").font(.caption2.weight(.bold)).tracking(1.5).foregroundStyle(.secondary)
            Text("\(candidate.kind == .jog ? "Run" : "Walk") at \(candidate.start.formatted(date: .omitted, time: .shortened))")
                .font(.headline)
            Text("\(Format.minutes(candidate.activeSeconds)) · \(Format.distance(candidate.distanceMeters, metric: metric))")
                .font(.subheadline).foregroundStyle(.secondary)
            Text("Was \(dogs.count > 1 ? "a dog" : defaultDog.name) with you?").font(.title3.weight(.bold))
            HStack(spacing: 10) {
                if dogs.count > 1 {
                    Menu("Yes, add it") {
                        ForEach(dogs) { d in Button(d.name) { importer.answer(candidate, dogIDs: [d.id]) } }
                        Button("All dogs") { importer.answer(candidate, dogIDs: dogs.map(\.id)) }
                    }
                    .buttonStyle(TintedButtonStyle())
                } else {
                    Button("Yes, add it") { importer.answer(candidate, dogIDs: [defaultDog.id]) }
                        .buttonStyle(TintedButtonStyle())
                }
                Button("Solo mission") { importer.answer(candidate, dogIDs: nil) }
                    .buttonStyle(TintedButtonStyle(tint: .white))
            }
        }
        .padding(18)
        .glassCard(radius: 28)
    }
}

/// "What did you play?" Free text, no list. Like "tug of war" or "puzzle toy".
struct PlayNoteView: View {
    let activity: Activity
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        Form {
            Section {
                TextField("Tug of war, puzzle toy, fetch...", text: $text)
                    .submitLabel(.done)
                    .onSubmit(save)
            } header: {
                Text("What did you play?")
            } footer: {
                Text("Optional. Shows up in today's log instead of just \"Play\".")
            }
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiSky, .lokiMint, .lokiLilac]))
        .navigationTitle("Play note")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
        }
        .onAppear { text = activity.note ?? "" }
    }

    private func save() {
        DataController.shared.setNote(text, for: activity)
        dismiss()
    }
}
