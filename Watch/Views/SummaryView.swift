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

    private static let seconds = 10.0
    private var tint: Color { summary.reward?.badge.color ?? summary.record.kind.color }

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack {
                if showTrail || summary.reward != nil {
                    PawTrailCountdown(tint: tint, seconds: Self.seconds, start: opened, reduceMotion: reduceMotion)
                }

                VStack(spacing: h * 0.025) {
                    if let reward = summary.reward {
                        rewardBadge(reward.badge, size: h * 0.36)
                        Text(reward.badge.title)
                            .font(.system(size: h * 0.11, weight: .heavy))
                            .foregroundStyle(reward.badge.color)
                            .multilineTextAlignment(.center)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(reward.badge.line)
                            .font(.footnote)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    } else {
                        // The little scene gets its own strip up top. Only things like laser beams fly past its edges.
                        SummaryScene(style: scene, tint: kind.color,
                                     width: geo.size.width * 0.8, height: h * 0.14,
                                     animating: popped && !reduceMotion)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        progressRing(size: h * 0.33)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(summary.todayMinutes) of \(summary.goal) minutes today")
                        Text("\(kind.title) done")
                            .font(.system(size: h * 0.105, weight: .heavy))
                            .foregroundStyle(kind.color)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(statLine)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    // Same capsule as the Start button, a touch shorter so everything fits.
                    Button { close() } label: {
                        Text("Done")
                            .font(.headline)
                            .foregroundStyle(tint)
                            .frame(maxWidth: .infinity, minHeight: max(32, h * 0.16))
                            .background(tint.opacity(0.16), in: Capsule())
                            .overlay(Capsule().strokeBorder(tint.opacity(0.4)))
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 8)
                .opacity(popped ? 1 : 0)
            }
        }
        .background(GlowBackground(colors: [tint, tint.opacity(0.5), .clear], strength: 1.1))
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

    private var kind: ActivityKind { summary.record.kind }

    /// "12 min · 0.84 mi"
    private var statLine: String {
        var parts = [Format.minutes(summary.record.activeSeconds)]
        if kind.tracksDistance { parts.append(Format.distance(summary.record.distanceMeters, metric: model.metric)) }
        return parts.joined(separator: " · ")
    }

    /// Same look as the Walk page's circle: frosted glass with a glowing edge, here filled toward today's goal.
    private func progressRing(size: CGFloat) -> some View {
        let progress = min(1, Double(summary.todayMinutes) / Double(max(1, summary.goal)))
        let line = size * 0.075
        return ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle().stroke(kind.color.opacity(0.22), lineWidth: line)
            Circle()
                .trim(from: 0, to: popped ? max(0.01, progress) : 0)
                .stroke(AngularGradient(colors: [kind.color.opacity(0.6), kind.color], center: .center),
                        style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: kind.color.opacity(0.6), radius: 4)
                .animation(.easeOut(duration: 1).delay(0.2), value: popped)
            VStack(spacing: -2) {
                Text("\(summary.todayMinutes)")
                    .font(.system(size: size * 0.34, weight: .heavy, design: .rounded))
                    .foregroundStyle(kind.color)
                    .minimumScaleFactor(0.6)
                Text("of \(summary.goal) min")
                    .font(.system(size: size * 0.13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .minimumScaleFactor(0.7)
            }
            .padding(line)
        }
        .frame(width: size, height: size)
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
