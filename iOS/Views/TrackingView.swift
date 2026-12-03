import SwiftUI
import SwiftData

/// Pick an activity and who's coming, then start on this iPhone or on the Apple Watch.
struct StartTrackingView: View {
    /// Which activity is picked when the screen opens (whatever the Start button was showing).
    var initialKind: ActivityKind = .walk
    var onStartPhone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @AppStorage(Selection.key) private var selectedID = ""

    @State private var kind: ActivityKind = .walk
    @State private var chosen: Set<UUID> = []
    @State private var watchMessage: String?
    @State private var watchStatus = WatchLauncher.status()
    @State private var chime = ChimeSettings.load()

    private let kinds: [ActivityKind] = [.walk, .jog, .play]

    private var names: String { dogs.filter { chosen.contains($0.id) }.map(\.name).joined(separator: " & ") }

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

                    VStack(spacing: 10) {
                        Button {
                            PhoneTracker.shared.start(kind, dogIDs: Array(chosen), dogNames: names)
                            onStartPhone()
                            dismiss()
                        } label: {
                            Label("Start \(kind.title.lowercased()) on iPhone", systemImage: "iphone")
                        }
                        .buttonStyle(TintedButtonStyle(tint: kind.color))
                        .disabled(chosen.isEmpty)

                        if watchStatus.canStartOnWatch {
                            Button {
                                WatchLauncher.start(kind) { ok in
                                    withAnimation {
                                        watchMessage = ok ? "Starting on your watch. Check your wrist." : "Couldn't reach your watch. Open LOKI on it and try again."
                                    }
                                    if ok { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { dismiss() } }
                                }
                            } label: {
                                Label("Start on Apple Watch", systemImage: "applewatch")
                            }
                            .buttonStyle(TintedButtonStyle(tint: .white))
                            .disabled(chosen.isEmpty)
                        }
                    }
                    .padding(.top, 4)
                    .sensoryFeedback(.success, trigger: watchMessage)

                    if let watchMessage {
                        Label(watchMessage, systemImage: "applewatch.radiowaves.left.and.right")
                            .font(.footnote).foregroundStyle(.secondary)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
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
            if let dog = currentDog(dogs, selectedID: selectedID) { chosen = [dog.id] }
        }
    }

    /// Quick pick for the timer chime, right before starting. Remembered for next time.
    private var chimeRow: some View {
        HStack(spacing: 10) {
            Image(systemName: chime.applies(to: kind) ? "bell.fill" : "bell.slash")
                .foregroundStyle(chime.applies(to: kind) ? kind.color : Color.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text("Timer chime").font(.subheadline.weight(.bold))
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

    var body: some View {
        Group {
            if let summary {
                PhoneSummaryView(summary: summary, metric: metric, onDone: onClose)
                    .transition(.opacity)
            } else if let kind = tracker.kind {
                live(kind)
                    .transition(.opacity)
            } else {
                Color.black.onAppear(perform: onClose)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: summary == nil)
    }

    private func live(_ kind: ActivityKind) -> some View {
        ZStack {
            GlowBackground(colors: [kind.color, kind.color.opacity(0.4), .clear], strength: 1.2)
            VStack(spacing: 18) {
                Text(kind.title)
                    .font(.headline)
                    .foregroundStyle(kind.color)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(kind.color.opacity(0.14), in: Capsule())
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(Format.clock(tracker.elapsed(at: context.date)))
                        .font(.system(size: 80, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.lokiButter)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: Int(tracker.elapsed(at: context.date)))
                }
                if kind.tracksDistance {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Format.distanceValue(tracker.distanceMeters, metric: metric))
                            .font(.system(size: 44, weight: .bold)).monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(.snappy, value: Int(tracker.distanceMeters / 10))
                        Text(Format.distanceUnit(metric: metric).uppercased())
                            .font(.headline).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    if tracker.locationDenied {
                        Text("Location is off for LOKI, so distance can't be measured. Turn it on in Settings, Privacy & Security, Location Services.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }
                Spacer()
                if let toast {
                    Text(toast).font(.footnote.weight(.semibold)).foregroundStyle(Color.lokiLilac)
                        .multilineTextAlignment(.center)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                // Same three big round buttons as the watch: pee, poop, end.
                HStack(spacing: 28) {
                    RoundIconButton(symbol: "drop.fill", tint: .lokiLilac, label: "Log a pee", size: 80, floater: "drop.fill") { logBathroom(.pee) }
                    RoundIconButton(symbol: "circle", tint: .lokiLilac, label: "Log a poop", size: 80, poop: true, floater: "poop") { logBathroom(.poop) }
                    RoundIconButton(symbol: "stop.fill", tint: .lokiCoral, label: "End", size: 80) {
                        let name = walkerName.trimmingCharacters(in: .whitespaces)
                        guard let record = tracker.end(walker: name.isEmpty ? nil : name) else { return }
                        let reward = DataController.shared.finish(record)
                        summary = PhoneSummary(record: record, reward: reward)
                    }
                }
                .padding(.bottom, 12)
            }
            .padding(24)
        }
    }

    private func logBathroom(_ type: BathroomType) {
        let reward = DataController.shared.logBathroom(type, dogIDs: tracker.dogIDs)
        tracker.noteBathroom(type)
        withAnimation {
            toast = reward.map { "New badge: \($0.badge.title)! \($0.badge.line)" } ?? Quips.bathroom(type)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { withAnimation { toast = nil } }
    }
}

struct PhoneSummary {
    let record: ActivityRecord
    let reward: (badge: Badge, dogName: String)?
}

/// The end of a walk, jog or play: big and easy to read. What you did, any reward, a quick
/// "any pee or poop?" if none was logged, and how the dog seems afterwards.
struct PhoneSummaryView: View {
    let summary: PhoneSummary
    let metric: Bool
    var onDone: () -> Void
    @State private var note = ""

    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var popped = false
    @State private var shine = false
    @State private var pees = 0
    @State private var poops = 0
    @State private var pottyAnswered = false
    @State private var mood: DogMood?

    private var record: ActivityRecord { summary.record }
    private var tint: Color { summary.reward?.badge.color ?? record.kind.color }
    private var walkDogs: [Dog] { dogs.filter { record.dogIDs.contains($0.id) } }
    private var names: String { walkDogs.isEmpty ? "your dog" : walkDogs.map(\.name).joined(separator: " & ") }

    var body: some View {
        ZStack {
            GlowBackground(colors: [tint, tint.opacity(0.4), .clear], strength: 1.2)
            ScrollView {
                VStack(spacing: 18) {
                    header
                    stats
                    if record.kind != .play { pottyCard }
                    if record.kind == .play {
                        TextField("What did you play? (optional)", text: $note)
                            .font(.title3)
                            .padding(16)
                            .glassCard(radius: 20)
                    }
                    moodCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 30)
                .padding(.bottom, 110)
                .opacity(popped ? 1 : 0)
            }
            VStack {
                Spacer()
                Button {
                    if !note.isEmpty { DataController.shared.setNote(note, forRecordID: record.id) }
                    onDone()
                } label: {
                    Text("Done").font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(TintedButtonStyle(tint: tint))
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
        }
        .onAppear {
            PottyCheck.markHandled(record.id.uuidString)
            countBathrooms()
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { popped = true }
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).delay(0.6).repeatForever(autoreverses: false)) { shine = true }
        }
        .sensoryFeedback(.success, trigger: pottyAnswered)
        .sensoryFeedback(.selection, trigger: mood)
    }

    // MARK: Parts

    @ViewBuilder
    private var header: some View {
        if let reward = summary.reward {
            badge(reward.badge)
            Text("NEW REWARD").font(.subheadline.weight(.bold)).tracking(2).foregroundStyle(.secondary)
            Text(reward.badge.title).font(.system(size: 38, weight: .heavy, design: .rounded))
                .foregroundStyle(reward.badge.color).multilineTextAlignment(.center)
            Text(reward.badge.line).font(.title3).multilineTextAlignment(.center).foregroundStyle(.secondary)
            Text("Earned by \(reward.dogName)").font(.headline).foregroundStyle(.secondary)
        } else {
            Image(systemName: record.kind.symbol)
                .font(.system(size: 60, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 130, height: 130)
                .background(tint.opacity(0.16), in: Circle())
                .overlay(Circle().strokeBorder(tint.opacity(0.5), lineWidth: 2))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(Color.black, tint)
                }
                .scaleEffect(popped ? 1 : 0.5)
                .accessibilityHidden(true)
            Text("\(record.kind.title) complete").font(.system(size: 38, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center)
            Text("with \(names)").font(.title3.weight(.semibold)).foregroundStyle(tint)
            Text(Quips.done(record.kind)).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    private var stats: some View {
        let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: cols, spacing: 12) {
            stat(Format.clock(record.activeSeconds), "Time", "timer")
            if record.kind.tracksDistance {
                stat(Format.distanceValue(record.distanceMeters, metric: metric), Format.distanceUnit(metric: metric) == "km" ? "Kilometers" : "Miles", "point.topleft.down.to.point.bottomright.curvepath.fill")
                stat(pace, metric ? "Min per km" : "Min per mile", "speedometer")
            }
            stat(record.start.formatted(date: .omitted, time: .shortened), "Started", "clock")
            if let dog = walkDogs.first {
                let today = RewardEngine.minutes(on: .now, in: DataController.shared.records().filter { $0.dogIDs.contains(dog.id) })
                stat("\(today) / \(dog.goalMinutes)", "\(dog.name)'s minutes today", "target")
            }
        }
    }

    private var pace: String {
        let units = record.distanceMeters / (metric ? 1000 : 1609.344)
        guard units > 0.05 else { return "--" }
        let perUnit = record.activeSeconds / units
        return String(format: "%d:%02d", Int(perUnit) / 60, Int(perUnit) % 60)
    }

    private var pottyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if pees + poops > 0 {
                Label("Bathroom on this \(record.kind.title.lowercased())", systemImage: "checkmark.seal.fill")
                    .font(.headline).foregroundStyle(Color.lokiLilac)
                HStack(spacing: 18) {
                    count(pees, "drop.fill", pees == 1 ? "pee" : "pees")
                    count(poops, nil, poops == 1 ? "poop" : "poops")
                }
            } else if pottyAnswered {
                Label("All set. Nothing logged.", systemImage: "checkmark.circle.fill")
                    .font(.headline).foregroundStyle(Color.lokiMint)
            } else {
                Text("Any pee or poop?").font(.title2.weight(.heavy))
                Text("Nothing was logged on this \(record.kind.title.lowercased()).").font(.body).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    pottyButton("Pee", symbol: "drop.fill") { log([.pee]) }
                    pottyButton("Poop", symbol: nil) { log([.poop]) }
                    pottyButton("Both", symbol: "checkmark.circle.fill") { log([.pee, .poop]) }
                }
                Button("Neither") { withAnimation { pottyAnswered = true } }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard(radius: 24)
    }

    private var moodCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(mood.map { "\(names) seems \($0.title.lowercased())" } ?? "How's \(names) after that?")
                .font(.title3.weight(.heavy))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 12) {
                ForEach(DogMood.allCases) { m in
                    Button {
                        guard mood == nil else { return }
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { mood = m }
                        DataController.shared.logMood(m, dogIDs: record.dogIDs)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: m.symbol)
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(mood == m ? Color.black.opacity(0.8) : m.color)
                                .frame(width: 56, height: 56)
                                .background(Circle().fill(mood == m ? m.color : m.color.opacity(0.15)))
                            Text(m.title).font(.subheadline.weight(.semibold))
                        }
                        .opacity(mood == nil || mood == m ? 1 : 0.35)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(m.title) mood")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard(radius: 24)
    }

    // MARK: Pieces

    private func stat(_ value: String, _ label: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(tint)
            Text(value)
                .font(.system(size: 32, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(radius: 22)
        .accessibilityElement(children: .combine)
    }

    private func count(_ n: Int, _ symbol: String?, _ word: String) -> some View {
        HStack(spacing: 8) {
            if let symbol { Image(systemName: symbol).font(.title2).foregroundStyle(Color.lokiLilac) }
            else { PoopShape().fill(Color.lokiLilac).frame(width: 26, height: 23) }
            Text("\(n) \(word)").font(.title2.weight(.heavy))
        }
    }

    private func pottyButton(_ title: String, symbol: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Group {
                    if let symbol { Image(systemName: symbol).font(.system(size: 28, weight: .semibold)) }
                    else { PoopShape().fill(Color.lokiLilac).frame(width: 30, height: 27) }
                }
                .foregroundStyle(Color.lokiLilac)
                .frame(height: 32)
                Text(title).font(.headline)
            }
            .frame(maxWidth: .infinity, minHeight: 92)
            .background(Color.lokiLilac.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(title.lowercased())")
    }

    private func log(_ types: [BathroomType]) {
        let at = record.end.addingTimeInterval(-60)
        for type in types { DataController.shared.logBathroom(type, dogIDs: record.dogIDs, at: at) }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
            pottyAnswered = true
            countBathrooms()
        }
    }

    private func countBathrooms() {
        let found = PottyCheck.bathrooms(during: record, in: DataController.shared.records())
        pees = found.filter { $0.bathroom == .pee }.count
        poops = found.filter { $0.bathroom == .poop }.count
    }

    private func badge(_ badge: Badge) -> some View {
        ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle().strokeBorder(badge.color.opacity(0.6), lineWidth: 2)
            BadgeIcon(badge: badge, earned: true, size: 130)
            Rectangle().fill(.white.opacity(0.25)).frame(width: 28).blur(radius: 8)
                .rotationEffect(.degrees(20)).offset(x: shine ? 120 : -120)
                .frame(width: 150, height: 150)
                .clipShape(Circle())
        }
        .frame(width: 150, height: 150)
        .shadow(color: badge.color.opacity(0.45), radius: 24)
        .scaleEffect(popped ? 1 : 0.4)
        .rotationEffect(.degrees(popped ? 0 : -12))
        .accessibilityHidden(true)
    }
}
