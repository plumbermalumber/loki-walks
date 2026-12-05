import SwiftUI
import SwiftData

/// The iPhone's live screen for a walk, jog or play running on the Apple Watch. Same look as a
/// walk tracked on the iPhone: who's out, the timer, distance, and Pee, Poop and End.
/// The watch keeps the walk and shows the summary when it ends; this closes on its own then.
struct WatchWalkView: View {
    @State private var mirror = WatchMirror.shared
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @AppStorage(Units.key) private var metric = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var ending = false
    @State private var pulse = false
    /// The watch didn't pick up a walk the iPhone asked it to start.
    @State private var noAnswer = false

    var body: some View {
        let update = mirror.latest
        let kind = update?.kind ?? .walk
        let walkDogs = dogs.filter { mirror.dogIDs.contains($0.id) }
        ZStack {
            GlowBackground(colors: [kind.color, kind.color.opacity(0.4), .lokiLilac.opacity(0.5)], strength: 1.2)
            VStack(spacing: 16) {
                header(kind, walkDogs: walkDogs, name: update?.dogName ?? "")
                Spacer(minLength: 0)
                if mirror.starting && noAnswer {
                    noAnswerCard
                } else {
                    timer(kind, update: update)
                    stats(kind, update: update)
                }
                Spacer(minLength: 0)
                buttons(kind)
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) {
                if let toast {
                    ToastLabel(text: toast)
                        .padding(.bottom, 130)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
        }
        .onAppear {
            pulse = true
            AirPodsPresses.shared.start(title: "LOKI \(kind.title.lowercased())")
        }
        // Asked the watch to start, and nothing after 15 seconds: say so, and offer the iPhone.
        .task(id: mirror.starting) {
            guard mirror.starting else { noAnswer = false; return }
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled, mirror.starting else { return }
            withAnimation { noAnswer = true }
        }
    }

    private func header(_ kind: ActivityKind, walkDogs: [Dog], name: String) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: -12) {
                ForEach(walkDogs.prefix(3)) { dog in
                    DogAvatar(dog: dog, size: 46)
                        .overlay(Circle().strokeBorder(Color.black.opacity(0.6), lineWidth: 2))
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle().fill(Color.lokiCoral)
                        .frame(width: 8, height: 8)
                        .opacity(pulse ? 1 : 0.3)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(), value: pulse)
                    Text(mirror.starting ? "STARTING ON YOUR WATCH" : (mirror.latest?.paused == true ? "PAUSED ON YOUR WATCH" : "LIVE ON YOUR WATCH"))
                        .font(.caption.weight(.heavy)).tracking(1.5)
                        .foregroundStyle(Color.lokiCoral)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Text(walkDogs.isEmpty ? (name.isEmpty ? kind.title : "\(kind.title) with \(name)")
                     : "\(kind.title) with \(DogNames.label(walkDogs.map(\.name)))")
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            Image(systemName: "applewatch")
                .font(.title3.weight(.bold))
                .foregroundStyle(kind.color)
                .frame(width: 48, height: 48)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(kind.color.opacity(0.4)))
                .accessibilityHidden(true)
        }
    }

    private func timer(_ kind: ActivityKind, update: MirrorUpdate?) -> some View {
        VStack(spacing: 6) {
            Image(systemName: kind.symbol)
                .font(.title.weight(.semibold))
                .foregroundStyle(kind.color)
                .symbolEffect(.pulse, isActive: !reduceMotion && update?.paused != true)
            Group {
                if let update, !mirror.starting {
                    Text(timerInterval: update.start...Date.distantFuture, countsDown: false)
                } else {
                    Text("0:00")
                }
            }
            .font(.system(size: 66, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Color.lokiButter)
            .lineLimit(1).minimumScaleFactor(0.5)
            .multilineTextAlignment(.center)
            .opacity(update?.paused == true ? 0.5 : 1)
            Text("Your watch is keeping time. The summary shows there when you end.")
                .font(.footnote).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private func stats(_ kind: ActivityKind, update: MirrorUpdate?) -> some View {
        HStack(spacing: 8) {
            if kind.tracksDistance {
                tile(Format.distanceValue(update?.distanceMeters ?? 0, metric: metric),
                     Format.distanceUnit(metric: metric).uppercased(),
                     symbol: "point.topleft.down.to.point.bottomright.curvepath.fill", tint: kind.color)
            }
            tile("\(mirror.pees)", mirror.pees == 1 ? "PEE" : "PEES", symbol: "drop.fill", tint: .lokiLilac)
            tile("\(mirror.poops)", mirror.poops == 1 ? "POOP" : "POOPS", symbol: nil, tint: .lokiLilac)
        }
    }

    private func tile(_ value: String, _ label: String, symbol: String?, tint: Color) -> some View {
        VStack(spacing: 4) {
            Group {
                if let symbol { Image(systemName: symbol).font(.subheadline.weight(.semibold)) }
                else { PoopShape().fill(tint).frame(width: 16, height: 14) }
            }
            .foregroundStyle(tint)
            .frame(height: 18)
            Text(value)
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.caption2.weight(.bold)).tracking(0.8).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard(radius: 18)
        .accessibilityElement(children: .combine)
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

    /// Pee, poop and end, in one glass tray, like a walk on the iPhone.
    private func buttons(_ kind: ActivityKind) -> some View {
        HStack(spacing: 24) {
            RoundIconButton(symbol: "drop.fill", tint: .lokiLilac, label: "Log a pee", size: 76, floater: "drop.fill") { log(.pee) }
            RoundIconButton(symbol: "circle", tint: .lokiLilac, label: "Log a poop", size: 76, poop: true, floater: "poop") { log(.poop) }
            if mirror.isConnected {
                RoundIconButton(symbol: "stop.fill", tint: .lokiCoral, label: "End on your watch", size: 76) {
                    guard !ending else { return }
                    ending = true
                    Task {
                        let sent = await mirror.send(PhoneCommand(end: true))
                        if !sent { show("End it on your watch") }
                        ending = false
                    }
                }
            } else {
                RoundIconButton(symbol: "xmark", tint: .secondary, label: "Close", size: 76) {
                    if mirror.starting { mirror.cancelStart() } else { mirror.hidden = true }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard(radius: 32)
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
