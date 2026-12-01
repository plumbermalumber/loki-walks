import SwiftUI
import SwiftData

/// Pick an activity and who's coming, then start on this iPhone or on the Apple Watch.
struct StartTrackingView: View {
    var onStartPhone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @AppStorage(Selection.key) private var selectedID = ""

    @State private var kind: ActivityKind = .walk
    @State private var chosen: Set<UUID> = []
    @State private var watchMessage: String?

    private let kinds: [ActivityKind] = [.walk, .jog, .play]

    var body: some View {
        ZStack {
            GlowBackground(colors: [kind.color, kind.color.opacity(0.5), .lokiLilac])
                .animation(.easeInOut(duration: 0.6), value: kind)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("What are we doing?").font(.title2.weight(.heavy))
                    HStack(spacing: 10) {
                        ForEach(kinds) { k in
                            Button { withAnimation(.snappy) { kind = k } } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: k.symbol).font(.title2)
                                    Text(k.title).font(.subheadline.weight(.bold))
                                }
                                .foregroundStyle(kind == k ? k.color : Color.secondary)
                                .frame(maxWidth: .infinity, minHeight: 88)
                                .background(kind == k ? k.color.opacity(0.16) : Color.white.opacity(0.04),
                                            in: RoundedRectangle(cornerRadius: 20))
                                .overlay(RoundedRectangle(cornerRadius: 20)
                                    .strokeBorder(kind == k ? k.color.opacity(0.5) : Color.white.opacity(0.1)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(kind == k ? .isSelected : [])
                        }
                    }
                    Text(kind.tagline).font(.subheadline).foregroundStyle(.secondary)

                    if dogs.count > 1 {
                        Text("Who's coming?").font(.headline).padding(.top, 4)
                        VStack(spacing: 0) {
                            ForEach(dogs) { dog in
                                Toggle(dog.name, isOn: Binding(
                                    get: { chosen.contains(dog.id) },
                                    set: { on in if on { chosen.insert(dog.id) } else { chosen.remove(dog.id) } }))
                                .padding(.vertical, 8)
                            }
                        }
                        .padding(.horizontal, 16)
                        .glassCard()
                    }

                    Button {
                        PhoneTracker.shared.start(kind, dogIDs: Array(chosen))
                        onStartPhone()
                        dismiss()
                    } label: {
                        Label("Start on iPhone", systemImage: "iphone")
                    }
                    .buttonStyle(TintedButtonStyle(tint: kind.color))
                    .disabled(chosen.isEmpty)

                    if WatchLauncher.status().canStartOnWatch {
                        Button {
                            WatchLauncher.start(kind) { ok in
                                watchMessage = ok ? "Starting on your watch. Check your wrist." : "Couldn't reach your watch. Open LOKI on it and try again."
                                if ok { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { dismiss() } }
                            }
                        } label: {
                            Label("Start on Apple Watch", systemImage: "applewatch")
                        }
                        .buttonStyle(TintedButtonStyle(tint: .white))
                    }
                    if let watchMessage {
                        Text(watchMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                    if kind.tracksDistance {
                        Text("Distance uses your iPhone's GPS and keeps counting with the screen off. Your location never leaves your phone.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(20)
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        }
        .onAppear {
            if let dog = currentDog(dogs, selectedID: selectedID) { chosen = [dog.id] }
        }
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
        let paused = tracker.isPaused
        return ZStack {
            GlowBackground(colors: [kind.color, kind.color.opacity(0.4), .clear], strength: paused ? 0.4 : 1.2)
                .animation(.easeInOut(duration: 0.6), value: paused)
            VStack(spacing: 18) {
                Text(paused ? "Paused · sniff break" : kind.title)
                    .font(.headline)
                    .foregroundStyle(kind.color)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(kind.color.opacity(0.14), in: Capsule())
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(Format.clock(tracker.elapsed(at: context.date)))
                        .font(.system(size: 80, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.lokiButter.opacity(paused ? 0.5 : 1))
                        .contentTransition(.numericText())
                }
                if kind.tracksDistance {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Format.distanceValue(tracker.distanceMeters, metric: metric))
                            .font(.system(size: 44, weight: .bold)).monospacedDigit()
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
                Button { RecallSound.shared.play() } label: {
                    Label("Recall sound", systemImage: "speaker.wave.2.fill")
                }
                .buttonStyle(TintedButtonStyle(tint: .lokiSky))
                HStack(spacing: 12) {
                    ForEach(BathroomType.allCases) { type in
                        Button {
                            let reward = DataController.shared.logBathroom(type, dogIDs: tracker.dogIDs)
                            withAnimation {
                                toast = reward.map { "New badge: \($0.badge.title)! \($0.badge.line)" } ?? Quips.bathroom(type)
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { withAnimation { toast = nil } }
                        } label: {
                            Label(type.title, systemImage: type == .pee ? "drop.fill" : "leaf.fill")
                        }
                        .buttonStyle(TintedButtonStyle(tint: .lokiLilac))
                    }
                }
                if let toast {
                    Text(toast).font(.footnote.weight(.semibold)).foregroundStyle(Color.lokiLilac)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                HStack(spacing: 12) {
                    Button(paused ? "Resume" : "Pause") { tracker.togglePause() }
                        .buttonStyle(TintedButtonStyle(tint: .lokiButter))
                    Button("End") {
                        let name = walkerName.trimmingCharacters(in: .whitespaces)
                        guard let record = tracker.end(walker: name.isEmpty ? nil : name) else { return }
                        let reward = DataController.shared.finish(record)
                        summary = PhoneSummary(record: record, reward: reward)
                    }
                    .buttonStyle(TintedButtonStyle(tint: .lokiCoral))
                }
            }
            .padding(24)
        }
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
            Image(systemName: badge.symbol).font(.system(size: 56, weight: .semibold)).foregroundStyle(badge.color)
            Rectangle().fill(.white.opacity(0.25)).frame(width: 28).blur(radius: 8)
                .rotationEffect(.degrees(20)).offset(x: shine ? 120 : -120)
        }
        .frame(width: 150, height: 150)
        .clipShape(Circle())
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
