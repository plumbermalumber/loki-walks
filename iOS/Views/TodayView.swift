import SwiftUI
import SwiftData
import Charts

struct TodayView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Query(sort: \Activity.start, order: .reverse) private var activities: [Activity]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @State private var showingProfile = false
    @State private var birthdayDog: Dog?
    @AppStorage(Selection.key) private var selectedID = ""
    @Environment(WorkoutImporter.self) private var importer
    @State private var showingAdd = false
    @State private var showingStart = false
    @State private var showingChallenge = false
    @State private var showingTracking = PhoneTracker.shared.isActive
    @State private var tracker = PhoneTracker.shared
    @State private var editingNote: Activity?
    @State private var appeared = false
    @State private var showingReorder = false
    @State private var barsGrown = false
    @State private var pickedDay: Date?
    @State private var historyFocus: HistoryMetric?
    @State private var startKind: ActivityKind = .walk
    @State private var showingSupport = false
    @State private var showingRewards = false
    @AppStorage(DogOrder.key) private var dogOrderRaw = ""
    @State private var showingSettings = false
    @State private var sitterCardDog: Dog?
    @State private var showingMood = false
    @State private var pottyRecord: ActivityRecord?
    @Environment(\.scenePhase) private var scenePhase

    /// After a walk or jog with no pee or poop logged (on the watch, by Siri, or ended from the lock screen).
    private func checkPotty() {
        guard !showingTracking, sitterCardDog == nil, pottyRecord == nil else { return }
        pottyRecord = PottyCheck.next(in: activities.map(\.record))
    }

    private func checkSitterCard() {
        // Any dog that just arrived for a stay, not only the one showing.
        sitterCardDog = dogs.first { $0.isVisiting && !UserDefaults.standard.bool(forKey: SitterQuickCard.seenKey($0)) }
    }
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("today.logOpen") private var logOpen = false
    @AppStorage(TodayCard.storageKey) private var orderRaw = TodayCard.defaultOrder
    @AppStorage(TodayCard.hiddenKey) private var hiddenRaw = TodayCard.defaultHidden
    @AppStorage(Units.key) private var metric = false
    @AppStorage(LocalAI.enabledKey) private var aiEnabled = false
    @AppStorage(BathroomForecast.showKey) private var pottyForecast = false

    private var dog: Dog? { currentDog(dogs, selectedID: selectedID) }

    private var dogRecords: [ActivityRecord] {
        guard let dog else { return [] }
        return activities.filter { $0.dogIDs.contains(dog.id) }.map(\.record)
    }

    /// Celebrates once a year per dog, the first time LOKI opens on their birthday.
    private func checkBirthday() {
        let cal = Calendar.current
        let year = cal.component(.year, from: .now)
        for dog in dogs {
            guard let birthday = dog.birthday else { continue }
            let b = cal.dateComponents([.month, .day], from: birthday)
            let t = cal.dateComponents([.month, .day], from: .now)
            let key = "celebrated.\(dog.id.uuidString).\(year)"
            if b.month == t.month, b.day == t.day, !UserDefaults.standard.bool(forKey: key) {
                UserDefaults.standard.set(true, forKey: key)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { birthdayDog = dog }
                return
            }
        }
    }

    private var todayWeights: [WeightEntry] {
        guard let dog else { return [] }
        return weights.filter { $0.dogID == dog.id && Calendar.current.isDateInToday($0.date) }
    }

    private func previousWeight(before entry: WeightEntry) -> Double? {
        weights.first { $0.dogID == entry.dogID && $0.date < entry.date }?.pounds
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
                            ForEach(importer.candidates) { candidate in
                                ImportCard(candidate: candidate, dogs: dogs, defaultDog: dog)
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }
                            if let card = birthdayCard(dog) { card }
                            // The rest is in the order the person chose.
                            ForEach(Array(TodayCard.visible(order: orderRaw, hidden: hiddenRaw).enumerated()), id: \.element) { index, card in
                                Group {
                                    switch card {
                                    case .start:
                                        Button { showingStart = true } label: { RotatingStartLabel(current: $startKind) }
                                            .buttonStyle(TintedButtonStyle())
                                    case .challenge:
                                        Button { showingChallenge = true } label: { ChallengeButtonLabel(dog: dog).id(showingChallenge) }
                                            .buttonStyle(TintedButtonStyle(tint: .lokiLilac))
                                    case .progress: heroCard(dog)
                                    case .bathroom: bathroomCard(dog)
                                    case .week: weekCard(dog)
                                    case .log: logCard
                                    case .rewards: rewardsCard(dog)
                                    case .mood: MoodCard(dog: dog) { if !TabSwipe.recentlySwiped { showingMood = true } }
                                    case .weight: WeightCard(dog: dog)
                                    case .care: CareCard(dog: dog)
                                    case .meds: MedsCard(dog: dog)
                                    case .grooming: GroomingCard(dog: dog)
                                    }
                                }
                                // Cards drift in one after another.
                                .opacity(appeared ? 1 : 0)
                                .offset(y: appeared ? 0 : 16)
                                .animation(.spring(response: 0.6, dampingFraction: 0.85).delay(Double(index) * 0.07), value: appeared)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                    .animation(.spring(response: 0.5, dampingFraction: 0.85), value: orderRaw)
                }
                // Scrolling down tucks the tab bar away, scrolling up brings it back.
                .tucksTabBar()
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingSettings) { NavigationStack { SettingsView(showsDone: true) } }
            .sheet(item: $historyFocus) { focus in
                if let dog { NavigationStack { DogHistoryView(dog: dog, metric: focus, showsDone: true) } }
            }
            .sheet(item: $pottyRecord) { record in PottyCheckView(record: record) }
            .task(id: activities.first?.id) {
                try? await Task.sleep(for: .seconds(1.5))
                checkPotty()
            }
            .onChange(of: scenePhase) { _, phase in if phase == .active { checkPotty() } }
            .onChange(of: showingTracking) { _, on in if !on { checkPotty() } }
            .sheet(isPresented: $showingMood) {
                if let dog { NavigationStack { MoodHistoryView(dog: dog, showsDone: true) } }
            }
            .sheet(isPresented: $showingSupport) {
                NavigationStack { SupportView(showsDone: true) }
            }
            .navigationDestination(isPresented: $showingRewards) { RewardsView() }
            .fullScreenCover(item: $birthdayDog) { dog in
                BirthdayView(dog: dog) { birthdayDog = nil }
                    .presentationBackground(.clear)
            }
            .onAppear(perform: checkBirthday)
            // A sitter sees the quick card the first time a visiting dog shows up.
            .task(id: dogs.map(\.visitingUntil)) { checkSitterCard() }
            .sheet(item: $sitterCardDog) { dog in
                SitterQuickCard(dog: dog)
                    .onDisappear { UserDefaults.standard.set(true, forKey: SitterQuickCard.seenKey(dog)) }
            }
            .sheet(isPresented: $showingProfile) {
                if let dog { NavigationStack { DogEditView(dog: dog, showsClose: true) } }
            }
            .sheet(isPresented: $showingReorder) {
                NavigationStack { ReorderTodayView(orderRaw: $orderRaw, hiddenRaw: $hiddenRaw) }
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showingAdd) {
                NavigationStack { AddActivityView(preselected: dog) }
            }
            .sheet(isPresented: $showingChallenge) {
                if let dog { NavigationStack { ChallengeView(dog: dog) } }
            }
            .sheet(isPresented: $showingStart) {
                NavigationStack { StartTrackingView(initialKind: startKind) { showingTracking = true } }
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
            // A walk ended by Siri: its summary still shows on the iPhone.
            .onChange(of: tracker.endedElsewhere != nil) { _, ended in if ended { showingTracking = true } }
            .onAppear {
                appeared = true
                // One time: the new, calmer Today (no Last 7 days, log or weight until added back).
                if !UserDefaults.standard.bool(forKey: "today.defaults.49") {
                    UserDefaults.standard.set(true, forKey: "today.defaults.49")
                    if hiddenRaw.isEmpty { hiddenRaw = TodayCard.defaultHidden }
                }
                // One time: the new Shots and vet visits card starts off, a tap away in Customize Today.
                if !UserDefaults.standard.bool(forKey: "today.defaults.50") {
                    UserDefaults.standard.set(true, forKey: "today.defaults.50")
                    var off = TodayCard.hiddenSet(hiddenRaw)
                    off.insert(.care)
                    hiddenRaw = TodayCard.allCases.filter { off.contains($0) }.map(\.rawValue).joined(separator: ",")
                }
                // One time: the new Medicine and Grooming cards start off, a tap away in Customize Today.
                if !UserDefaults.standard.bool(forKey: "today.defaults.56") {
                    UserDefaults.standard.set(true, forKey: "today.defaults.56")
                    var off = TodayCard.hiddenSet(hiddenRaw)
                    off.formUnion([.meds, .grooming])
                    hiddenRaw = TodayCard.allCases.filter { off.contains($0) }.map(\.rawValue).joined(separator: ",")
                }
            }
        }
    }

    // MARK: Top buttons

    /// Tap the photo and these spring out to its left: add by hand, Settings, then rearrange.
    private var fanItems: [FanItem] {
        // Settings is always the last one out, at the far end, on every page.
        [FanItem(id: "settings", symbol: "gearshape", label: "Settings") { showingSettings = true },
         FanItem(id: "reorder", symbol: "line.3.horizontal", label: "Customize Today") { showingReorder = true },
         FanItem(id: "add", symbol: "plus", label: "Add an activity by hand") { showingAdd = true }]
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

    /// The title and the photo button share one line, so nothing is wasted at the top.
    /// With more than one dog, tap the title to switch dogs.
    private var header: some View {
        PageTopBar {
            if dogs.count > 1 {
                Menu {
                    ForEach(DogOrder.sorted(dogs, raw: dogOrderRaw)) { d in
                        Button { withAnimation(.snappy) { selectedID = d.id.uuidString } } label: {
                            if d.id == dog?.id { Label(d.name, systemImage: "checkmark") } else { Text(d.name) }
                        }
                    }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        PageTitle(text: dog.map { "\($0.name)'s Day" } ?? "Today")
                        Image(systemName: "chevron.down.circle.fill")
                            .font(.title3).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.primary)
                }
                .accessibilityLabel("\(dog?.name ?? "Dog")'s Day. Switch dog")
            } else {
                PageTitle(text: dog.map { "\($0.name)'s Day" } ?? "Today")
            }
        } trailing: {
            if let dog {
                FanMenu(items: fanItems, triggerLabel: "\(dog.name)'s profile", openAction: { showingProfile = true }) {
                    DogAvatar(dog: dog, size: 42)
                }
            }
        }
    }

    private func heroCard(_ dog: Dog) -> some View {
        let today = RewardEngine.minutes(on: .now, in: dogRecords)
        let goal = max(1, dog.goalMinutes)
        let byKind = Dictionary(grouping: todayActivities.filter { $0.kind.isTimed }, by: \.kind)
            .mapValues { $0.reduce(0.0) { $0 + $1.activeSeconds } / 60 }
        let done = today >= goal

        return HStack(alignment: .center, spacing: 18) {
            ActivityRing(byKind: byKind, goal: Double(goal), minutes: today, done: done)
                .frame(width: 128, height: 128)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: done ? "trophy.fill" : "pawprint.fill").accessibilityHidden(true)
                    Text(done ? "Goal hit" : "Active today")
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(done ? Color.lokiGold : Color.lokiMint)

                Text(Quips.progress(minutes: today, goal: goal))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach([ActivityKind.walk, .jog, .play], id: \.self) { kind in
                        activityRow(kind, Int((byKind[kind] ?? 0).rounded()))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
        .glassCard(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(today) of \(goal) active minutes today")
    }

    private func activityRow(_ kind: ActivityKind, _ minutes: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: kind.symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(minutes > 0 ? Color.black.opacity(0.75) : kind.color)
                .frame(width: 24, height: 24)
                .background(Circle().fill(minutes > 0 ? kind.color : kind.color.opacity(0.15)))
            Text(kind.title).font(.subheadline.weight(.semibold))
            Spacer(minLength: 4)
            Text("\(minutes)m")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(minutes > 0 ? Color.primary : Color.secondary)
                .contentTransition(.numericText())
        }
    }

    /// The last 7 days: stacked by walk, jog and play, with the goal line.
    /// Touch and drag across the bars to see any day.
    private func weekCard(_ dog: Dog) -> some View {
        let cal = Calendar.current
        // Only this week's records, sorted out once (not 28 times over every walk ever logged).
        let weekStart = cal.date(byAdding: .day, value: -7, to: cal.startOfDay(for: .now)) ?? .distantPast
        let recent = dogRecords.filter { $0.end >= weekStart }
        let days: [DayMinutes] = (0..<7).reversed().compactMap { offset in
            guard let d = cal.date(byAdding: .day, value: -offset, to: .now) else { return nil }
            return DayMinutes(date: cal.startOfDay(for: d), minutes: RewardEngine.minutes(on: d, in: recent))
        }
        let slices: [DaySlice] = days.flatMap { day in
            [ActivityKind.walk, .jog, .play].map { kind in
                let minutes = recent
                    .filter { $0.kind == kind && cal.isDate($0.start, inSameDayAs: day.date) }
                    .reduce(0.0) { $0 + $1.activeSeconds } / 60
                return DaySlice(date: day.date, kind: kind, minutes: minutes)
            }
        }
        let avg = days.isEmpty ? 0 : days.reduce(0) { $0 + $1.minutes } / days.count
        let met = days.filter { $0.minutes >= dog.goalMinutes }.count
        let best = days.max { $0.minutes < $1.minutes }
        let picked = pickedDay.flatMap { p in days.first { cal.isDate($0.date, inSameDayAs: p) } }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Last 7 days").font(.headline)
                Spacer()
                if let picked {
                    Text("\(picked.date.formatted(.dateTime.weekday(.wide))): \(picked.minutes) min")
                        .font(.caption.weight(.bold)).foregroundStyle(Color.lokiMint)
                        .contentTransition(.numericText())
                } else {
                    Text("Touch a bar for details").font(.caption).foregroundStyle(.secondary)
                }
            }
            Chart {
                ForEach(slices) { slice in
                    BarMark(x: .value("Day", slice.date, unit: .day),
                            y: .value("Minutes", barsGrown ? slice.minutes : 0))
                        .foregroundStyle(by: .value("Activity", slice.kind.title))
                        .cornerRadius(4)
                        .opacity(picked == nil || cal.isDate(slice.date, inSameDayAs: picked!.date) ? 1 : 0.35)
                }
                RuleMark(y: .value("Goal", dog.goalMinutes))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(.white.opacity(0.5))
                    .annotation(position: .top, alignment: .leading) {
                        Text("Goal \(dog.goalMinutes)").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    }
            }
            .chartForegroundStyleScale([
                ActivityKind.walk.title: ActivityKind.walk.color,
                ActivityKind.jog.title: ActivityKind.jog.color,
                ActivityKind.play.title: ActivityKind.play.color
            ])
            .chartLegend(.hidden)
            .chartXSelection(value: $pickedDay)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { value in
                    AxisValueLabel {
                        if let date = value.as(Date.self) {
                            Text(cal.isDateInToday(date) ? "Today" : date.formatted(.dateTime.weekday(.abbreviated)))
                                .fontWeight(cal.isDateInToday(date) ? .bold : .regular)
                        }
                    }
                }
            }
            .chartYAxis(.hidden)
            .chartYScale(domain: 0...Double(max(dog.goalMinutes, days.map(\.minutes).max() ?? 0, 1)) * 1.15)
            .frame(height: 150)
            .noTabSwipe()
            .sensoryFeedback(.selection, trigger: picked?.date)
            // Bars grow up from zero the first time the page shows.
            .onAppear { withAnimation(.spring(response: 0.8, dampingFraction: 0.8).delay(0.25)) { barsGrown = true } }
            .accessibilityLabel("Active minutes for the last 7 days")
            .accessibilityValue(days.map { "\($0.date.formatted(.dateTime.weekday(.wide))) \($0.minutes) minutes" }.joined(separator: ", "))

            HStack(spacing: 6) {
                ForEach([ActivityKind.walk, .jog, .play], id: \.self) { kind in
                    HStack(spacing: 4) {
                        Circle().fill(kind.color).frame(width: 7, height: 7)
                        Text(kind.title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .accessibilityHidden(true)

            HStack(spacing: 10) {
                weekStat("\(avg) min", "Daily average")
                weekStat("\(met) of 7", "Goals met")
                weekStat(best.map { $0.minutes > 0 ? $0.date.formatted(.dateTime.weekday(.abbreviated)) : "None" } ?? "None", "Best day")
            }
        }
        .padding(18)
        .glassCard(radius: 28)
    }

    private func weekStat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.subheadline.weight(.heavy))
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { logOpen.toggle() }
            } label: {
                HStack {
                    Text("Today's log").font(.headline)
                    Spacer()
                    Text("\(todayActivities.count + todayWeights.count)")
                        .font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(logOpen ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Today's log, \(todayActivities.count + todayWeights.count) entries")
            .accessibilityHint(logOpen ? "Folds the log up" : "Opens the log")
            if logOpen { logRows.padding(.top, 10).transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .padding(18)
        .glassCard(radius: 28)
        .clipped()
    }

    @ViewBuilder
    private var logRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            if todayActivities.isEmpty && todayWeights.isEmpty {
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
                    .swipeToDelete { DataController.shared.delete(activity) }
                if activity.id != todayActivities.last?.id || !todayWeights.isEmpty { Divider().overlay(.white.opacity(0.08)) }
            }
            // Weigh-ins from today, added automatically when the weight changes.
            ForEach(todayWeights) { entry in
                WeightRow(entry: entry, previous: previousWeight(before: entry), metric: metric)
                if entry.id != todayWeights.last?.id { Divider().overlay(.white.opacity(0.08)) }
            }
        }
    }

    /// The streak and the newest badges. Tap for every badge.
    private func rewardsCard(_ dog: Dog) -> some View {
        let records = dogRecords
        let earned = DataController.shared.allEarned(for: dog, records: records)
        let streak = RewardEngine.currentStreak(in: records, goal: dog.goalMinutes)
        let recent = earned.sorted { $0.value > $1.value }.prefix(3).map(\.key)
        return Button { showingRewards = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "flame.fill")
                    .font(.title2)
                    .foregroundStyle(Color.lokiPeach)
                    .frame(width: 48, height: 48)
                    .background(Color.lokiPeach.opacity(0.16), in: Circle())
                    .symbolEffect(.bounce, value: streak)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(streak == 0 ? "No streak yet" : "\(StreakText.headline(streak).big) streak").font(.headline)
                    Text("\(earned.count) of \(Badge.allCases.count) badges").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                HStack(spacing: -10) {
                    ForEach(recent, id: \.self) { badge in
                        BadgeIcon(badge: badge, earned: true, size: 34, lively: false)
                            .background(Circle().fill(.black.opacity(0.5)))
                    }
                }
                .accessibilityHidden(true)
                Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .glassCard(radius: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens all badges")
    }

    /// When each happened last, big and easy to read, plus today's count.
    private func bathroomCard(_ dog: Dog) -> some View {
        let breaks = dogRecords.filter { $0.kind == .bathroom }
        let today = todayActivities.filter { $0.kind == .bathroom }
        return HStack(spacing: 12) {
            ForEach(BathroomType.allCases) { type in
                let times = breaks.filter { $0.bathroom == type }.map(\.end)
                bathroomTile(type, last: times.max(),
                             today: today.filter { $0.bathroomRaw == type.rawValue }.count,
                             forecast: aiEnabled && pottyForecast ? BathroomForecast.make(times, type: type) : nil)
            }
        }
    }

    private func bathroomTile(_ type: BathroomType, last: Date?, today: Int, forecast: BathroomForecast?) -> some View {
        Button {
            guard !TabSwipe.recentlySwiped else { return }
            historyFocus = type == .pee ? .pee : .poop
        } label: {
            bathroomTileBody(type, last: last, today: today, forecast: forecast)
        }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the \(type == .pee ? "pee" : "poop") history")
    }

    private func bathroomTileBody(_ type: BathroomType, last: Date?, today: Int, forecast: BathroomForecast?) -> some View {
        let target = dog?.goal(for: type) ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Group {
                    if type == .poop {
                        PoopShape().fill(Color.lokiLilac).frame(width: 18, height: 16)
                    } else {
                        Image(systemName: "drop.fill").foregroundStyle(Color.lokiLilac)
                    }
                }
                .accessibilityHidden(true)
                Text(type == .pee ? "Last pee" : "Last poop").font(.subheadline.weight(.bold)).foregroundStyle(Color.lokiLilac)
                Spacer(minLength: 0)
                Image(systemName: "chart.bar.fill").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                // One fixed size for both tiles. If the long form doesn't fit, the short form
                // ("1h 13m ago") is used instead, so the text never shrinks on its own.
                ViewThatFits(in: .horizontal) {
                    Text(last.map { Format.ago($0) } ?? "Not yet")
                    Text(last.map { Format.agoShort($0) } ?? "Not yet")
                }
                .font(.title3.weight(.heavy))
                .lineLimit(1)
            }
            Text(target > 0 ? "\(today) of \(target) today" : (today == 0 ? "None today" : "\(today) today"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(target > 0 && today >= target ? Color.lokiMint : Color.secondary)
            if let forecast {
                // On-device estimate from the last two weeks. Only shown with LOKI AI on.
                Label("Next \(forecast.nextText)", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lokiGold)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .accessibilityLabel("Estimate: next \(type.title.lowercased()) \(forecast.nextText)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(radius: 24)
        .accessibilityElement(children: .combine)
    }
}

struct DaySlice: Identifiable {
    let date: Date
    let kind: ActivityKind
    let minutes: Double
    var id: String { "\(date.timeIntervalSince1970)-\(kind.rawValue)" }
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

/// The parts of Today a person can reorder.
enum TodayCard: String, CaseIterable, Identifiable {
    case start, challenge, progress, bathroom, rewards, week, log, mood, weight, care, meds, grooming

    static let storageKey = "todayOrder"
    /// Cards taken off Today, still there to add back.
    static let hiddenKey = "todayHidden"

    static func hiddenSet(_ raw: String) -> Set<TodayCard> {
        Set(raw.split(separator: ",").compactMap { TodayCard(rawValue: String($0)) })
    }

    static func visible(order raw: String, hidden: String) -> [TodayCard] {
        let off = hiddenSet(hidden)
        return order(from: raw).filter { !off.contains($0) }
    }
    static let defaultOrder = "start,challenge,progress,bathroom,week,log"
    /// Off to start with, a tap away in Customize Today: a calmer first look.
    static let defaultHidden = "week,log,weight,care,meds,grooming"

    var id: String { rawValue }
    var onToday: String { "on." + rawValue }
    var offToday: String { "off." + rawValue }

    var title: String {
        switch self {
        case .start: return "Start a walk"
        case .challenge: return "Daily challenge"
        case .progress: return "Today's progress"
        case .bathroom: return "Bathroom"
        case .week: return "Last 7 days"
        case .log: return "Today's log"
        case .rewards: return "Streak and badges"
        case .mood: return "Mood"
        case .weight: return "Weight"
        case .care: return "Shots and vet visits"
        case .meds: return "Medicine"
        case .grooming: return "Grooming and care"
        }
    }

    var symbol: String {
        switch self {
        case .start: return "play.fill"
        case .challenge: return "questionmark.bubble.fill"
        case .progress: return "chart.bar.fill"
        case .bathroom: return "drop.fill"
        case .week: return "calendar"
        case .log: return "list.bullet"
        case .rewards: return "medal.fill"
        case .mood: return "heart.fill"
        case .weight: return "scalemass.fill"
        case .care: return "cross.case.fill"
        case .meds: return "pills.fill"
        case .grooming: return "bubbles.and.sparkles.fill"
        }
    }

    /// Reads the saved order, keeping any card that's missing (so new cards always show up).
    static func order(from raw: String) -> [TodayCard] {
        var cards = raw.split(separator: ",").compactMap { TodayCard(rawValue: String($0)) }
        for card in allCases where !cards.contains(card) {
            // New cards land in their natural spot: bathroom right under today's progress.
            if card == .challenge, let i = cards.firstIndex(of: .start) {
                cards.insert(card, at: i + 1)
            } else if card == .bathroom, let i = cards.firstIndex(of: .progress) {
                cards.insert(card, at: i + 1)
            } else if card == .mood, let i = cards.firstIndex(of: .bathroom) ?? cards.firstIndex(of: .progress) {
                cards.insert(card, at: i + 1)
            } else if card == .weight, let i = cards.firstIndex(of: .mood) {
                cards.insert(card, at: i + 1)
            } else if card == .rewards, let i = cards.firstIndex(of: .bathroom) ?? cards.firstIndex(of: .progress) {
                cards.insert(card, at: i + 1)
            } else {
                cards.append(card)
            }
        }
        return cards
    }
}

struct ReorderTodayView: View {
    @Binding var orderRaw: String
    @Binding var hiddenRaw: String
    @Environment(\.dismiss) private var dismiss
    @State private var shown: [TodayCard] = []
    @State private var hidden: [TodayCard] = []

    var body: some View {
        List {
            Section {
                // Different ids in each section: a card moving between them is drawn fresh,
                // with its line and drag handle, instead of reusing the old row.
                ForEach(shown, id: \.onToday) { card in
                    HStack(spacing: 12) {
                        // One tap takes it off Today. Nothing to confirm: it's only hidden, never deleted.
                        Button { remove(card) } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.white, Color.lokiCoral)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove \(card.title)")
                        Label(card.title, systemImage: card.symbol)
                    }
                }
                .onMove { from, to in
                    shown.move(fromOffsets: from, toOffset: to)
                    save()
                }
            } header: {
                Text("On Today")
            } footer: {
                Text("Drag the handles to reorder. Tap the red button to remove a card. You can add it back below.")
            }
            .glassRows()

            if !hidden.isEmpty {
                Section {
                    ForEach(hidden, id: \.offToday) { card in
                        Button { add(card) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.white, Color.lokiMint)
                                Label(card.title, systemImage: card.symbol).foregroundStyle(.primary)
                            }
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Add \(card.title)")
                    }
                } header: {
                    Text("More cards")
                } footer: {
                    Text("Tap to add back to Today.")
                }
                .glassRows()
            }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiLilac]))
        .navigationTitle("Customize Today")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: shown)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Reset") {
                    withAnimation {
                        let off = TodayCard.hiddenSet(TodayCard.defaultHidden)
                        let all = TodayCard.order(from: TodayCard.defaultOrder)
                        shown = all.filter { !off.contains($0) }
                        hidden = all.filter { off.contains($0) }
                    }
                    save()
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }.fontWeight(.bold)
            }
        }
        .onAppear {
            let off = TodayCard.hiddenSet(hiddenRaw)
            let all = TodayCard.order(from: orderRaw)
            shown = all.filter { !off.contains($0) }
            hidden = all.filter { off.contains($0) }
        }
    }

    private func remove(_ card: TodayCard) {
        withAnimation(.snappy) {
            shown.removeAll { $0 == card }
            if !hidden.contains(card) { hidden.insert(card, at: 0) }
        }
        save()
    }

    private func add(_ card: TodayCard) {
        withAnimation(.snappy) {
            hidden.removeAll { $0 == card }
            if !shown.contains(card) { shown.append(card) }
        }
        save()
    }

    /// Changes show on Today right away, no Done needed.
    private func save() {
        orderRaw = (shown + hidden).map(\.rawValue).joined(separator: ",")
        hiddenRaw = hidden.map(\.rawValue).joined(separator: ",")
    }
}

/// A weigh-in row in Today's log, with the change since the last one.
struct WeightRow: View {
    let entry: WeightEntry
    let previous: Double?
    let metric: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "scalemass.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.lokiGold)
                .frame(width: 36, height: 36)
                .background(Color.lokiGold.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text("Weigh-in").font(.subheadline.weight(.bold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(entry.date, format: .dateTime.hour().minute())
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let now = Format.weight(entry.pounds, metric: metric)
        guard let previous else { return now }
        let change = entry.pounds - previous
        guard abs(change) >= 0.05 else { return now }
        return "\(now) (\(change > 0 ? "+" : "-")\(Format.weight(abs(change), metric: metric)))"
    }
}

extension View {
    /// Swipe a row left to show a delete button, or keep swiping to delete it, like Mail.
    func swipeToDelete(_ action: @escaping () -> Void) -> some View { modifier(SwipeToDelete(action: action)) }
}

private struct SwipeToDelete: ViewModifier {
    let action: () -> Void
    @State private var offset: CGFloat = 0
    @State private var open = false
    @State private var width: CGFloat = 340
    private let button: CGFloat = 76

    func body(content: Content) -> some View {
        content
            .background(Color.black.opacity(0.001))
            .offset(x: offset)
            .background(alignment: .trailing) {
                Button(role: .destructive) { delete() } label: {
                    Image(systemName: "trash.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: max(button, -offset), height: 44)
                        .background(Color.lokiCoral, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .opacity(offset < -8 ? 1 : 0)
                .accessibilityHidden(true)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            // Simultaneous so the page still scrolls up and down over the row.
            .simultaneousGesture(
                DragGesture(minimumDistance: 16)
                    .onChanged { value in
                        let dx = value.translation.width
                        guard abs(dx) > abs(value.translation.height) else { return }
                        offset = min(0, (open ? -button : 0) + dx)
                    }
                    .onEnded { value in
                        guard offset != 0 || open else { return }
                        let end = (open ? -button : 0) + value.predictedEndTranslation.width
                        if end < -width * 0.6 {
                            delete()
                        } else {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                open = end < -button / 2
                                offset = open ? -button : 0
                            }
                        }
                    }
            )
            .noTabSwipe()
            .accessibilityAction(named: "Delete", delete)
    }

    private func delete() {
        withAnimation(.easeIn(duration: 0.2)) { offset = -width }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(.snappy) { action() }
        }
    }
}


/// The day's active minutes as one ring: walk, jog and play laid end to end in their own colors,
/// filling toward the goal. The number sits in the middle. A gold glow and a little trophy when the goal is hit.
private struct ActivityRing: View {
    let byKind: [ActivityKind: Double]
    let goal: Double
    let minutes: Int
    let done: Bool
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var segments: [(kind: ActivityKind, start: Double, end: Double)] {
        var out: [(kind: ActivityKind, start: Double, end: Double)] = []
        var at = 0.0
        for kind in [ActivityKind.walk, .jog, .play] {
            let value = (byKind[kind] ?? 0) / goal
            guard value > 0, at < 1 else { continue }
            let end = min(1, at + value)
            out.append((kind, at, end))
            at = end
        }
        return out
    }

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: 14)
            ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                Circle()
                    .trim(from: grown ? seg.start : 0, to: grown ? seg.end : 0)
                    .stroke(seg.kind.color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            if done {
                Circle().stroke(Color.lokiGold.opacity(0.35), lineWidth: 2).padding(-10)
                    .shadow(color: .lokiGold.opacity(0.6), radius: 8)
            }
            VStack(spacing: -2) {
                Text("\(minutes)")
                    .font(.system(size: 42, weight: .heavy, design: .rounded))
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("of \(Int(goal)) min")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
        }
        .onAppear {
            if reduceMotion { grown = true } else {
                withAnimation(.spring(response: 0.9, dampingFraction: 0.8).delay(0.15)) { grown = true }
            }
        }
        .accessibilityHidden(true)
    }
}
