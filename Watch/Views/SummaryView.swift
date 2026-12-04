import SwiftUI

/// After a session: a reward if one was unlocked, otherwise a short summary.
/// Closes itself after 10 seconds (a dog walks a trail of paw prints around the edge). Tap anywhere to close sooner.
struct SummaryView: View {
    let summary: WatchModel.Summary
    @Environment(WatchModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var popped = false
    @State private var shine = false
    @State private var opened = Date()
    /// One of ten little scenes, different each time.
    @State private var scene = SummaryScene.Style.allCases.randomElement() ?? .stroll
    /// The paw trail around the edge shows up now and then, not every time.
    @State private var showTrail = Int.random(in: 0..<3) == 0
    /// The scene plays over the top or the bottom of the numbers, for variety.
    @State private var sceneOnTop = Bool.random()

    private static let seconds = 10.0
    private var tint: Color { summary.reward?.badge.color ?? summary.record.kind.color }

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack {
                if showTrail || summary.reward != nil {
                    PawTrailCountdown(tint: tint, seconds: Self.seconds, start: opened, reduceMotion: reduceMotion)
                }

                VStack(spacing: h * 0.03) {
                    if let reward = summary.reward {
                        rewardBadge(reward.badge, size: h * 0.38)
                        Text(reward.badge.title)
                            .font(.system(size: h * 0.12, weight: .heavy))
                            .foregroundStyle(reward.badge.color)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.7)
                        Text(reward.badge.line)
                            .font(.system(size: h * 0.08, weight: .medium))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                            .minimumScaleFactor(0.8)
                    } else {
                        // No words here. Words are saved for badges. The scene plays over this (see below).
                        progressRing(size: h * 0.54)
                            .accessibilityLabel("\(summary.record.kind.title) complete. \(summary.todayMinutes) of \(summary.goal) minutes today")
                    }
                    HStack(spacing: 5) {
                        stat(Format.minutes(summary.record.activeSeconds), size: h)
                        if summary.record.kind.tracksDistance {
                            stat(Format.distance(summary.record.distanceMeters, metric: model.metric), size: h)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 8)
                .opacity(popped ? 1 : 0)

                // The fun part runs right over the numbers, top or bottom, and never blocks a tap.
                if summary.reward == nil {
                    SummaryScene(style: scene, tint: summary.record.kind.color,
                                 width: geo.size.width, height: h * 0.34,
                                 animating: popped && !reduceMotion)
                        .frame(maxHeight: .infinity, alignment: sceneOnTop ? .top : .bottom)
                        .offset(y: sceneOnTop ? h * 0.02 : -h * 0.04)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .background(GlowBackground(colors: [tint, .clear, .clear], strength: 1.1))
        .contentShape(Rectangle())
        .onTapGesture { close() }
        .accessibilityAction(named: "Close") { close() }
        .task {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { popped = true }
            opened = .now
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 1.6).delay(0.6).repeatForever(autoreverses: false)) { shine = true }
            }
            try? await Task.sleep(for: .seconds(Self.seconds))
            close()
        }
    }

    private func close() {
        guard model.summary != nil else { return }
        withAnimation { model.summary = nil }
    }

    private func rewardBadge(_ badge: Badge, size: CGFloat) -> some View {
        ZStack {
            Circle().fill(.ultraThinMaterial)
            BadgeIcon(badge: badge, earned: true, size: size)
            Rectangle()
                .fill(.white.opacity(0.25))
                .frame(width: size * 0.22)
                .blur(radius: 6)
                .rotationEffect(.degrees(20))
                .offset(x: shine ? size : -size)
                .frame(width: size, height: size)
                .clipShape(Circle())
        }
        .frame(width: size, height: size)
        .shadow(color: badge.color.opacity(0.45), radius: 12)
        .scaleEffect(popped ? 1 : 0.4)
        .rotationEffect(.degrees(popped ? 0 : -12))
        .accessibilityHidden(true)
    }

    private func progressRing(size: CGFloat) -> some View {
        let progress = min(1, Double(summary.todayMinutes) / Double(max(1, summary.goal)))
        let line = size * 0.1
        return ZStack {
            Circle().stroke(summary.record.kind.color.opacity(0.2), lineWidth: line)
            Circle()
                .trim(from: 0, to: popped ? progress : 0)
                .stroke(summary.record.kind.color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 1).delay(0.2), value: popped)
            VStack(spacing: 0) {
                Text("\(summary.todayMinutes)").font(.system(size: size * 0.3, weight: .heavy, design: .rounded))
                Text("/ \(summary.goal) min").font(.system(size: size * 0.15, weight: .semibold)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.todayMinutes) of \(summary.goal) minutes today")
    }

    private func stat(_ value: String, size h: CGFloat) -> some View {
        Text(value)
            .font(.system(size: h * 0.105, weight: .heavy, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .glassCard(radius: 14)
    }
}

/// Right after a walk or jog with nothing logged: "Any pee or poop?" Pee, Poop, Both, or No.
struct PottyAskView: View {
    let record: ActivityRecord
    @Environment(WatchModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Any pee or poop?")
                    .font(.title3.weight(.heavy))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                Text("Nothing was logged on this \(record.kind.title.lowercased()).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    Button("Pee") { model.answerPotty([.pee]) }
                        .buttonStyle(TintedButtonStyle(tint: .lokiLilac))
                    Button("Poop") { model.answerPotty([.poop]) }
                        .buttonStyle(TintedButtonStyle(tint: .lokiLilac))
                }
                Button("Both") { model.answerPotty([.pee, .poop]) }
                    .buttonStyle(TintedButtonStyle(tint: .lokiLilac))
                Button("No, all good") { model.answerPotty([]) }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 6)
        }
        .background(GlowBackground(colors: [.lokiLilac, .clear, .clear], strength: 1.0))
    }
}
