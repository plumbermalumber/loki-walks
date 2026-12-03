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

struct PhoneSummaryView: View {
    let summary: PhoneSummary
    let metric: Bool
    var onDone: () -> Void
    @State private var note = ""

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var popped = false
    @State private var shine = false

    private var tint: Color { summary.reward?.badge.color ?? summary.record.kind.color }

    var body: some View {
        ZStack {
            GlowBackground(colors: [tint, tint.opacity(0.4), .clear], strength: 1.2)
            VStack(spacing: 14) {
                Spacer()
                if let reward = summary.reward {
                    badge(reward.badge)
                    Text("NEW REWARD").font(.caption.weight(.bold)).tracking(2).foregroundStyle(.secondary)
                    Text(reward.badge.title).font(.largeTitle.weight(.heavy)).foregroundStyle(reward.badge.color)
                    Text(reward.badge.line).font(.body).multilineTextAlignment(.center).foregroundStyle(.secondary)
                    Text("Earned by \(reward.dogName)").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Image(systemName: "checkmark")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(tint)
                        .frame(width: 110, height: 110)
                        .background(tint.opacity(0.16), in: Circle())
                        .scaleEffect(popped ? 1 : 0.5)
                    Text("\(summary.record.kind.title) complete").font(.largeTitle.weight(.heavy))
                    Text(Quips.done(summary.record.kind)).font(.body).foregroundStyle(.secondary)
                }
                if summary.record.kind == .play {
                    TextField("What did you play? (optional)", text: $note)
                        .padding(14)
                        .glassCard(radius: 16)
                        .padding(.top, 4)
                }
                HStack(spacing: 12) {
                    stat(Format.minutes(summary.record.activeSeconds), "Time")
                    if summary.record.kind.tracksDistance {
                        stat(Format.distance(summary.record.distanceMeters, metric: metric), "Distance")
                    }
                }
                .padding(.top, 8)
                Spacer()
                Button("Done") {
                    if !note.isEmpty { DataController.shared.setNote(note, forRecordID: summary.record.id) }
                    onDone()
                }
                .buttonStyle(TintedButtonStyle(tint: tint))
            }
            .padding(24)
            .opacity(popped ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { popped = true }
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).delay(0.6).repeatForever(autoreverses: false)) { shine = true }
        }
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

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard(radius: 18)
    }
}
