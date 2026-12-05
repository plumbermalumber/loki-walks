import SwiftUI
import SwiftData

/// The iPhone's live screen for a walk, jog or play running on the Apple Watch. Same look as a
/// walk tracked on the iPhone: who's out, the timer, distance, and Pee, Poop and End.
/// Uses the very same layout as a walk on the iPhone (LiveWalkLayout).
struct WatchWalkView: View {
    @State private var mirror = WatchMirror.shared
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @AppStorage(Units.key) private var metric = false
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var ending = false
    /// The watch didn't pick up a walk the iPhone asked it to start.
    @State private var noAnswer = false

    var body: some View {
        Group {
            if let ended = mirror.ended {
                // The walk ended (here or on the watch): the same summary as a walk on the iPhone.
                PhoneSummaryView(summary: ended, metric: metric) { mirror.closeSummary() }
                    .transition(.opacity)
            } else if mirror.latest == nil {
                wrappingUp
                    .transition(.opacity)
            } else {
                live
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: mirror.ended == nil)
        .animation(.easeInOut(duration: 0.35), value: mirror.latest == nil)
    }

    /// The walk just ended on the watch: a moment while it arrives for the summary.
    private var wrappingUp: some View {
        ZStack {
            GlowBackground(colors: [Color.lokiMint, Color.lokiMint.opacity(0.4), .clear], strength: 1.0)
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text("Saving your walk…").font(.title3.weight(.heavy))
            }
        }
        // If the watch never sends the summary, this closes on its own.
        .task {
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled, mirror.latest == nil, mirror.ended == nil else { return }
            mirror.closeSummary()
        }
    }

    @ViewBuilder
    private var live: some View {
        let update = mirror.latest
        let kind = update?.kind ?? .walk
        let walkDogs = dogs.filter { mirror.dogIDs.contains($0.id) }
        let connected = mirror.isConnected
        LiveWalkLayout(
            kind: kind,
            dogs: walkDogs,
            status: mirror.starting ? "STARTING ON YOUR WATCH"
                : (update?.paused == true ? "PAUSED ON YOUR WATCH" : "LIVE ON YOUR WATCH"),
            paused: update?.paused == true,
            elapsed: { date in
                guard let update, !mirror.starting else { return 0 }
                return max(0, date.timeIntervalSince(update.start))
            },
            distanceMeters: update?.distanceMeters ?? 0,
            pees: mirror.pees,
            poops: mirror.poops,
            metric: metric,
            fallbackName: update?.dogName ?? "",
            toast: toast,
            endLabel: connected ? "End on your watch" : "Close",
            endSymbol: connected ? "stop.fill" : "xmark",
            endTint: connected ? .lokiCoral : .secondary,
            corner: LiveWalkLayout.corner("applewatch", tint: kind.color, label: "On your watch"),
            replacement: mirror.starting && noAnswer ? AnyView(noAnswerCard) : nil,
            onPee: { log(.pee) },
            onPoop: { log(.poop) },
            onEnd: { endTapped(connected: connected) }
        )
        .onAppear {
            AirPodsPresses.shared.start(title: "LOKI \(kind.title.lowercased())")
            HeadGestures.shared.start()
        }
        // The weather where you are, for the chip at the top, every 10 minutes.
        .task {
            WalkWeather.shared.reset()
            while !Task.isCancelled {
                await WeatherCheck.shared.updateWalkWeather()
                try? await Task.sleep(for: .seconds(600))
            }
        }
        // Asked the watch to start, and nothing after 15 seconds: say so, and offer the iPhone.
        .task(id: mirror.starting) {
            guard mirror.starting else { noAnswer = false; return }
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled, mirror.starting else { return }
            withAnimation { noAnswer = true }
        }
    }

    private func endTapped(connected: Bool) {
        guard connected else {
            if mirror.starting { mirror.cancelStart() } else { mirror.hidden = true }
            return
        }
        guard !ending else { return }
        ending = true
        Task {
            let sent = await mirror.send(PhoneCommand(end: true))
            if !sent { show("End it on your watch") }
            ending = false
        }
    }

    private var noAnswerCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "applewatch.slash").font(.largeTitle).foregroundStyle(Color.lokiCoral)
            Text("Your watch didn't start it").font(.title3.weight(.heavy))
            Text("Is it on your wrist and unlocked? You can track this one on your iPhone instead.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button {
                guard let kind = mirror.latest?.kind else { return }
                let ids = mirror.dogIDs
                let names = DogNames.label(dogs.filter { ids.contains($0.id) }.map(\.name))
                mirror.cancelStart()
                // A moment for this screen to close before the iPhone's own live screen opens.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    PhoneTracker.shared.start(kind, dogIDs: ids.isEmpty ? DataController.shared.defaultDogIDs() : ids, dogNames: names)
                }
            } label: {
                Label("Track on iPhone", systemImage: "iphone")
            }
            .buttonStyle(TintedButtonStyle(tint: .lokiMint))
        }
        .padding(18)
        .glassCard(radius: 24)
    }

    private func log(_ type: BathroomType) {
        let reward = LiveLog.bathroom(type, lockScreen: false)
        show(reward.map { Quips.badge($0.badge.title) } ?? Quips.bathroom(type))
    }

    private func show(_ text: String) {
        withAnimation { toast = text }
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            withAnimation { toast = nil }
        }
    }
}
