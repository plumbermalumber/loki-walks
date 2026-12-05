import SwiftUI
import SwiftData

/// Pick an activity and who's coming, then Start. With LOKI on a paired Apple Watch it starts
/// on the watch (which measures best) and shows live on the iPhone too. No watch, or it doesn't
/// answer: it runs on the iPhone.
struct StartTrackingView: View {
    /// Which activity is picked when the screen opens (whatever the Start button was showing).
    var initialKind: ActivityKind = .walk
    var onStartPhone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @AppStorage(Selection.key) private var selectedID = ""

    @State private var kind: ActivityKind = .walk
    @State private var chosen: Set<UUID> = []
    @State private var started = false
    @State private var watchStatus = WatchLauncher.status()
    @State private var chime = ChimeSettings.load()

    private let kinds: [ActivityKind] = [.walk, .play, .jog]

    private var names: String { DogNames.label(dogs.filter { chosen.contains($0.id) }.map(\.name)) }

    var body: some View {
        ZStack {
            GlowBackground(colors: [kind.color, kind.color.opacity(0.5), .lokiLilac])
                .animation(.easeInOut(duration: 0.6), value: kind)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("What are we doing?").font(.title2.weight(.heavy))
                    HStack(spacing: 10) {
                        ForEach(kinds) { k in
                            kindCard(k)
                        }
                    }
                    Text(kind.tagline)
                        .font(.subheadline).foregroundStyle(.secondary)
                        .contentTransition(.opacity)
                        .animation(.easeInOut, value: kind)

                    if dogs.count > 1 {
                        Text("Who's coming?").font(.headline).padding(.top, 4)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(dogs) { dog in dogChip(dog) }
                            }
                            .padding(.vertical, 4)
                        }
                        .noTabSwipe()
                    }

                    chimeRow

                    Button(action: start) {
                        Label("Start \(kind.title.lowercased())", systemImage: kind.symbol)
                    }
                    .buttonStyle(TintedButtonStyle(tint: kind.color))
                    .disabled(chosen.isEmpty)
                    .padding(.top, 4)
                    .sensoryFeedback(.success, trigger: started)

                    Label(watchStatus.canStartOnWatch
                          ? "Starts on your Apple Watch and shows live here too."
                          : "Runs on this iPhone.",
                          systemImage: watchStatus.canStartOnWatch ? "applewatch.radiowaves.left.and.right" : "iphone")
                        .font(.footnote).foregroundStyle(.secondary)
                    if chosen.isEmpty {
                        Text("Pick at least one dog.").font(.footnote).foregroundStyle(Color.lokiCoral)
                    }
                    Text(kind.tracksDistance
                         ? "Distance uses GPS and keeps counting with the screen off. Your location never leaves your devices."
                         : "Play is timed only. No location needed.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(20)
            }
        }
        .navigationTitle("Start")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        }
        .sensoryFeedback(.selection, trigger: kind)
        .onAppear {
            kind = initialKind
            watchStatus = WatchLauncher.status()
            // Everyone at first (most people walk their dogs together), then whoever came last time.
            chosen = Set(Pack.usual(from: dogs.map(\.id)))
        }
    }

    /// One Start. On the watch when there is one (the iPhone shows it live right away), else here.
    private func start() {
        let ids = Array(chosen)
        let names = self.names
        let kind = self.kind
        Pack.remember(ids)
        started = true
        guard watchStatus.canStartOnWatch else {
            PhoneTracker.shared.start(kind, dogIDs: ids, dogNames: names)
            onStartPhone()
            dismiss()
            return
        }
        let attempt = StartAttempt()
        WatchLauncher.sendDogs(ids)
        WatchLauncher.start(kind) { ok in
            guard !ok else { return }
            // The watch couldn't be reached (off the wrist, locked or out of range): use the iPhone.
            attempt.failed = true
            WatchMirror.shared.cancelStart()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                PhoneTracker.shared.start(kind, dogIDs: ids, dogNames: names)
            }
        }
        dismiss()
        // The live screen opens once this sheet has closed (two screens can't open at once).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard !attempt.failed, !PhoneTracker.shared.isActive else { return }
            WatchMirror.shared.beginFromPhone(kind, dogIDs: ids, names: names)
        }
    }

    /// Whether the watch said no, shared by the two steps of starting.
    private final class StartAttempt {
        var failed = false
    }

    /// Quick pick for the timer chime, right before starting. Remembered for next time.
    private var chimeRow: some View {
        HStack(spacing: 10) {
            Image(systemName: chime.applies(to: kind) ? "bell.fill" : "bell.slash")
                .foregroundStyle(chime.applies(to: kind) ? kind.color : Color.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text("Activity timer").font(.subheadline.weight(.bold))
                Text(chime.applies(to: kind) ? chime.summary : (chime.isOn ? "Off for \(kind.title.lowercased())s" : "Off"))
                    .font(.caption).foregroundStyle(.secondary)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 8)
            Menu {
                Button { setChime(0) } label: { menuLabel("Off", chime.minutes == 0) }
                ForEach([5, 10, 15, 20, 30, 45, 60], id: \.self) { m in
                    Button { setChime(m) } label: { menuLabel("\(m) minutes", chime.minutes == m) }
                }
                if chime.minutes > 0 {
                    Divider()
                    Button {
                        chime.repeats.toggle()
                        saveChime()
                    } label: { menuLabel("Repeat every \(chime.minutes) min", chime.repeats) }
                }
            } label: {
                Text(chime.minutes == 0 ? "Set" : "\(chime.minutes) min")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 14).padding(.vertical, 8)
            }
            .glassChip()
            NavigationLink { ChimeSettingsView() } label: {
                Image(systemName: "slider.horizontal.3").font(.subheadline.weight(.semibold))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Chime settings")
        }
        .padding(12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onAppear { chime = ChimeSettings.load() }
    }

    @ViewBuilder
    private func menuLabel(_ title: String, _ on: Bool) -> some View {
        if on { Label(title, systemImage: "checkmark") } else { Text(title) }
    }

    private func setChime(_ minutes: Int) {
        chime.minutes = minutes
        if minutes > 0 {
            switch kind {
            case .walk: chime.walks = true
            case .jog: chime.jogs = true
            default: chime.play = true
            }
            if !chime.sound && !chime.vibrate { chime.sound = true; chime.vibrate = true }
        }
        saveChime()
    }

    private func saveChime() {
        chime.save()
        PhoneSync.shared.pushSnapshot()
    }

    private func kindCard(_ k: ActivityKind) -> some View {
        let on = kind == k
        return Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { kind = k } } label: {
            VStack(spacing: 8) {
                Image(systemName: k.symbol)
                    .font(.title)
                    .symbolEffect(.bounce, value: on)
                Text(k.title).font(.subheadline.weight(.bold))
            }
            .foregroundStyle(on ? k.color : Color.secondary)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(on ? k.color.opacity(0.18) : Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(on ? k.color.opacity(0.6) : Color.white.opacity(0.1), lineWidth: on ? 2 : 1))
            .scaleEffect(on ? 1.03 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(k.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Tap a dog's photo to bring them along, or leave them home.
    private func dogChip(_ dog: Dog) -> some View {
        let on = chosen.contains(dog.id)
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                if on { chosen.remove(dog.id) } else { chosen.insert(dog.id) }
            }
        } label: {
            VStack(spacing: 6) {
                DogAvatar(dog: dog, size: 58)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(on ? kind.color : Color.secondary)
                            .background(Circle().fill(.black.opacity(0.6)))
                    }
                    .opacity(on ? 1 : 0.5)
                    .scaleEffect(on ? 1 : 0.92)
                Text(dog.name).font(.caption.weight(.semibold)).lineLimit(1)
            }
            .frame(width: 72)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityLabel(dog.name)
        .accessibilityValue(on ? "Coming along" : "Staying home")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Full screen while tracking on the iPhone, then the summary and any reward.
struct TrackingFlowView: View {
    var onClose: () -> Void

    @State private var tracker = PhoneTracker.shared
    @State private var summary: PhoneSummary?
    @State private var toast: String?
    @AppStorage(Units.key) private var metric = false
    @AppStorage("walkerName") private var walkerName = ""
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @State private var toastTask: Task<Void, Never>?

    var body: some View {
        Group {
            if let shown = summary ?? tracker.endedElsewhere {
                PhoneSummaryView(summary: shown, metric: metric) {
                    tracker.endedElsewhere = nil
                    onClose()
                }
                .transition(.opacity)
            } else if let kind = tracker.kind {
                live(kind)
                    .transition(.opacity)
            } else {
                Color.black.onAppear(perform: onClose)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: summary == nil && tracker.endedElsewhere == nil)
    }

    private var walkDogs: [Dog] { dogs.filter { tracker.dogIDs.contains($0.id) } }

    private func live(_ kind: ActivityKind) -> some View {
        LiveWalkLayout(
            kind: kind,
            dogs: walkDogs,
            status: tracker.isPaused ? "PAUSED" : "LIVE",
            paused: tracker.isPaused,
            elapsed: { tracker.elapsed(at: $0) },
            distanceMeters: tracker.distanceMeters,
            pees: tracker.pees,
            poops: tracker.poops,
            metric: metric,
            note: tracker.locationDenied && kind.tracksDistance
                ? "Location is off for LOKI, so distance can't be measured. Turn it on in Settings, Privacy & Security, Location Services."
                : nil,
            toast: toast,
            corner: LiveWalkLayout.corner(tracker.isPaused ? "play.fill" : "pause.fill", tint: kind.color,
                                          label: tracker.isPaused ? "Resume" : "Pause") {
                withAnimation(.snappy) { tracker.togglePause() }
            },
            onPee: { logBathroom(.pee) },
            onPoop: { logBathroom(.poop) },
            onEnd: {
                let name = walkerName.trimmingCharacters(in: .whitespaces)
                guard let record = tracker.end(walker: name.isEmpty ? nil : name) else { return }
                let held = LiveLog.takeHeld()
                let reward = DataController.shared.finish(record) ?? held
                summary = PhoneSummary(record: record, reward: reward)
            }
        )
    }

    private func logBathroom(_ type: BathroomType) {
        let reward = LiveLog.bathroom(type, lockScreen: false)
        withAnimation {
            toast = reward.map { Quips.badge($0.badge.title) } ?? Quips.bathroom(type)
        }
        // A new toast restarts the clock, so a quick second log isn't cut short by the first one's timer.
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            withAnimation { toast = nil }
        }
    }
}

struct PhoneSummary {
    let record: ActivityRecord
    let reward: (badge: Badge, dogName: String)?
}

/// The end of a walk, jog or play: big and easy to read. A new reward gets its own full screen
/// first (RewardScreen, the badge moving just like in Rewards), then the summary: what you did,
/// a quick "any pee or poop?" if none was logged, and how the dog seems afterwards.
/// The summary closes itself after a countdown, and when you leave LOKI.
struct PhoneSummaryView: View {
    let summary: PhoneSummary
    let metric: Bool
    var onDone: () -> Void

    @State private var showingReward: Bool

    init(summary: PhoneSummary, metric: Bool, onDone: @escaping () -> Void) {
        self.summary = summary
        self.metric = metric
        self.onDone = onDone
        _showingReward = State(initialValue: summary.reward != nil)
    }

    @AppStorage(DogArt.animateKey) private var animatePhotos = true
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue
    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .loki }
    @State private var note = ""
    @State private var typingNote = false
    @State private var typed = ""

    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var popped = false
    @Environment(\.scenePhase) private var scenePhase
    /// When the summary closes on its own.
    @State private var deadline = Date().addingTimeInterval(PhoneSummaryView.seconds)
    @State private var closed = false
    static let seconds = 20.0
    @State private var pees = 0
    @State private var poops = 0
    @State private var pottyAnswered = false
    @State private var mood: DogMood?
    @State private var romp = ScreenRomp.Style.allCases.randomElement() ?? .squirrelChase
    @State private var todayMinutes = 0

    private var record: ActivityRecord { summary.record }
    private var tint: Color { record.kind.color }
    private var walkDogs: [Dog] { dogs.filter { record.dogIDs.contains($0.id) } }
    private var names: String { walkDogs.isEmpty ? "your dog" : walkDogs.map(\.name).joined(separator: " & ") }

    var body: some View {
        ZStack {
            if showingReward, let reward = summary.reward {
                let art = rewardArt
                RewardScreen(badge: reward.badge, dogName: reward.dogName, art: art.image, artIsCutout: art.cutout) {
                    withAnimation { showingReward = false }
                }
                .transition(.opacity)
            } else {
                ZStack {
                    GlowBackground(colors: [tint, tint.opacity(0.4), .clear], strength: 1.2)
                    // The 8-bit show plays across the whole screen, behind everything, like on the watch.
                    ScreenRomp(style: romp, tint: tint, animating: popped && !reduceMotion)
                        .opacity(0.9)
                        .accessibilityLabel(romp.name)
                    GeometryReader { geo in
                        // Everything on one page, sized to the screen. Only very large text sizes scroll.
                        ViewThatFits(in: .vertical) {
                            page(height: geo.size.height)
                            ScrollView { page(height: max(geo.size.height, 760)) }
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: showingReward)
        .onAppear {
            PottyCheck.markHandled(record.id.uuidString)
            if let dog = walkDogs.first {
                todayMinutes = RewardEngine.minutes(on: .now, in: DataController.shared.records().filter { $0.dogIDs.contains(dog.id) })
            }
            countBathrooms()
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { popped = true }
        }
        // The summary closes on its own, whether anyone is looking or not. Answering something
        // gives a little more time. Leaving LOKI closes it, so it's never waiting when you come back.
        .task(id: showingReward) {
            guard !showingReward else { return }
            deadline = Date().addingTimeInterval(Self.seconds)
            while !Task.isCancelled, Date() < deadline {
                // Never closes while you're typing what you played.
                if typingNote { moreTime() }
                try? await Task.sleep(for: .seconds(min(0.5, max(0.05, deadline.timeIntervalSinceNow))))
            }
            guard !Task.isCancelled else { return }
            done()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { done() }
        }
        .onChange(of: mood) { _, _ in moreTime() }
        .onChange(of: pottyAnswered) { _, _ in moreTime() }
        .onChange(of: note) { _, _ in moreTime() }
        .onChange(of: typingNote) { _, _ in moreTime() }
        .sensoryFeedback(.success, trigger: pottyAnswered)
        .sensoryFeedback(.selection, trigger: mood)
        .sensoryFeedback(.selection, trigger: note)
        .alert("What did you play?", isPresented: $typingNote) {
            TextField("Like hide and seek", text: $typed)
            Button("Save") {
                let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { note = text }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It shows in Today's log and in \(names)'s History.")
        }
    }

    private static let playIdeas = ["Fetch", "Tug", "Chase"]

    /// "What did you play?" in one tap, or Other to type it. Optional.
    private var playCard: some View {
        let custom = !note.isEmpty && !Self.playIdeas.contains(note)
        return VStack(alignment: .leading, spacing: 8) {
            Text("What did you play? (optional)").font(.subheadline.weight(.semibold))
            HStack(spacing: 8) {
                ForEach(Self.playIdeas, id: \.self) { idea in
                    chip(idea, on: note == idea) { note = note == idea ? "" : idea }
                }
                chip(custom ? note : "Other", on: custom) {
                    typed = custom ? note : ""
                    typingNote = true
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassCard(radius: 18)
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(on ? .bold : .semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(on ? tint.opacity(0.3) : Color.white.opacity(0.08), in: Capsule())
                .overlay(Capsule().strokeBorder(on ? tint.opacity(0.7) : Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func page(height: CGFloat) -> some View {
        VStack(spacing: 10) {
            header(height: height)
            stats
            if record.kind != .play { pottyCard }
            if record.kind == .play { playCard }
            moodCard
            Spacer(minLength: 0)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = max(0, Int(deadline.timeIntervalSince(context.date).rounded(.up)))
                Button(action: done) {
                    Text("Done (\(left))").font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                        .monospacedDigit()
                }
                .buttonStyle(TintedButtonStyle(tint: tint))
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .opacity(popped ? 1 : 0)
    }

    // MARK: Parts

    @ViewBuilder
    private func header(height: CGFloat) -> some View {
        // Room at the top for the 8-bit show to run around in, behind the title.
        Spacer(minLength: 0)
            .frame(height: min(120, max(40, height * 0.1)))
        VStack(spacing: 2) {
            Text("\(record.kind.title) complete")
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.6)
            Text("with \(names)").font(.headline).foregroundStyle(tint).lineLimit(1)
            Text(Quips.done(record.kind)).font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    /// One glass card: the numbers in a row, then today's progress toward the goal.
    private var stats: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                stat(Format.clock(record.activeSeconds), "Time", "timer")
                if record.kind.tracksDistance {
                    divider
                    stat(Format.distanceValue(record.distanceMeters, metric: metric), metric ? "Km" : "Miles",
                         "point.topleft.down.to.point.bottomright.curvepath.fill")
                    divider
                    stat(pace, metric ? "Min/km" : "Min/mi", "speedometer")
                } else {
                    divider
                    stat(record.start.formatted(date: .omitted, time: .shortened), "Started", "clock")
                }
            }
            if let dog = walkDogs.first {
                let today = todayMinutes
                let goal = max(1, dog.goalMinutes)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Label("\(dog.name) today", systemImage: "target").font(.caption.weight(.bold))
                        Spacer()
                        Text("\(today) / \(goal) min").font(.caption.weight(.heavy)).monospacedDigit()
                    }
                    .foregroundStyle(.secondary)
                    GeometryReader { bar in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.1))
                            Capsule().fill(tint)
                                .frame(width: bar.size.width * min(1, CGFloat(today) / CGFloat(goal)) * (popped ? 1 : 0))
                                .animation(.spring(response: 0.9, dampingFraction: 0.8).delay(0.3), value: popped)
                        }
                    }
                    .frame(height: 8)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(dog.name) today: \(today) of \(goal) minutes")
            }
        }
        .padding(14)
        .glassCard(radius: 22)
    }

    private var divider: some View {
        Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1, height: 44)
    }

    private var pace: String {
        let units = record.distanceMeters / (metric ? 1000 : 1609.344)
        guard units > 0.05 else { return "--" }
        let perUnit = record.activeSeconds / units
        return String(format: "%d:%02d", Int(perUnit) / 60, Int(perUnit) % 60)
    }

    private var pottyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if pees + poops > 0 {
                HStack(spacing: 16) {
                    Label("Bathroom", systemImage: "checkmark.seal.fill")
                        .font(.headline).foregroundStyle(Color.lokiLilac)
                    Spacer()
                    count(pees, "drop.fill", pees == 1 ? "pee" : "pees")
                    count(poops, nil, poops == 1 ? "poop" : "poops")
                }
            } else if pottyAnswered {
                Label("All set. Nothing logged.", systemImage: "checkmark.circle.fill")
                    .font(.headline).foregroundStyle(Color.lokiMint)
            } else {
                Text("Any pee or poop?").font(.headline)
                HStack(spacing: 8) {
                    pottyButton("Pee", symbol: "drop.fill") { log([.pee]) }
                    pottyButton("Poop", symbol: nil) { log([.poop]) }
                    pottyButton("Both", symbol: "checkmark.circle.fill") { log([.pee, .poop]) }
                    pottyButton("Neither", symbol: "xmark") { withAnimation { pottyAnswered = true } }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassCard(radius: 22)
    }

    private var moodCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(mood.map { "\(names) seems \($0.title.lowercased())" } ?? "How's \(names) after that?")
                .font(.headline).lineLimit(1).minimumScaleFactor(0.8)
            HStack(spacing: 4) {
                ForEach(DogMood.allCases) { m in
                    Button {
                        guard mood == nil else { return }
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { mood = m }
                        DataController.shared.logMood(m, dogIDs: record.dogIDs)
                    } label: {
                        VStack(spacing: 4) {
                            Text(m.emoji)
                                .font(.system(size: 24))
                                .frame(width: 42, height: 42)
                                .background(Circle().fill(mood == m ? m.color.opacity(0.85) : m.color.opacity(0.15)))
                                .scaleEffect(mood == m ? 1.12 : 1)
                            Text(m.title).font(.caption2.weight(.semibold))
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .opacity(mood == nil || mood == m ? 1 : 0.35)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(m.title) mood")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassCard(radius: 22)
    }

    // MARK: Pieces

    private func stat(_ value: String, _ label: String, _ symbol: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(tint)
            Text(value)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func count(_ n: Int, _ symbol: String?, _ word: String) -> some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.headline).foregroundStyle(Color.lokiLilac) }
            else { PoopShape().fill(Color.lokiLilac).frame(width: 20, height: 18) }
            Text("\(n) \(word)").font(.headline.weight(.heavy))
        }
    }

    private func pottyButton(_ title: String, symbol: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Group {
                    if let symbol { Image(systemName: symbol).font(.system(size: 20, weight: .semibold)) }
                    else { PoopShape().fill(Color.lokiLilac).frame(width: 22, height: 20) }
                }
                .foregroundStyle(title == "Neither" ? Color.secondary : Color.lokiLilac)
                .frame(height: 22)
                Text(title).font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(Color.lokiLilac.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title == "Neither" ? "No pee or poop" : "Log \(title.lowercased())")
    }

    private func log(_ types: [BathroomType]) {
        let at = record.end.addingTimeInterval(-60)
        for type in types { DataController.shared.logBathroom(type, dogIDs: record.dogIDs, at: at) }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
            pottyAnswered = true
            countBathrooms()
        }
    }

    /// Closes the summary once, saving the note.
    private func done() {
        guard !closed else { return }
        closed = true
        if !note.isEmpty { DataController.shared.setNote(note, forRecordID: record.id) }
        onDone()
    }

    /// Answering something on the summary gives it more time before it closes.
    private func moreTime() {
        deadline = max(deadline, Date().addingTimeInterval(12))
    }

    private func countBathrooms() {
        let found = PottyCheck.bathrooms(during: record, in: DataController.shared.records())
        pees = found.filter { $0.bathroom == .pee }.count
        poops = found.filter { $0.bathroom == .poop }.count
    }

    /// The dog's photo for the badge, the same as in Rewards.
    private var rewardArt: (image: Image?, cutout: Bool) {
        guard let dog = walkDogs.first(where: { $0.name == summary.reward?.dogName }) ?? walkDogs.first,
              let photo = dog.photo else { return (nil, false) }
        if animatePhotos, let lifted = DogArt.shared.cutout(for: dog) { return (Image(uiImage: lifted), true) }
        return (UIImage(data: photo).map { Image(uiImage: $0) }, false)
    }
}
