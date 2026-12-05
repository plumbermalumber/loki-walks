import SwiftUI

/// After a session: a reward first if one was unlocked (about 4 seconds, or tap Next), then
/// always the summary. The summary closes itself after 10 seconds of being looked at (lowering your wrist
/// pauses the count, so it's still there when you look). Tap anywhere, or Done, to close sooner.
/// The reward gets the paw trail countdown; the summary plays one of the 8-bit shows.
struct SummaryView: View {
    let summary: WatchModel.Summary
    @Environment(WatchModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var popped = false
    @State private var shine = false
    @State private var opened = Date()
    /// One of the 8-bit shows, different each time.
    @State private var romp = ScreenRomp.Style.allCases.randomElement() ?? .squirrelChase

    private static let seconds = 10.0
    private static let rewardSeconds = 4.0
    /// True while the reward is showing, before the summary.
    @State private var showingReward: Bool

    init(summary: WatchModel.Summary) {
        self.summary = summary
        _showingReward = State(initialValue: summary.reward != nil)
    }
    private var tint: Color { showingReward ? (summary.reward?.badge.color ?? summary.record.kind.color) : summary.record.kind.color }

    var body: some View {
        ZStack {
            if showingReward {
                PawTrailCountdown(tint: tint, seconds: Self.rewardSeconds, start: opened, reduceMotion: reduceMotion)
            } else {
                // 8-bit fun across the whole screen. Characters wrap from one edge to the other.
                ScreenRomp(style: romp, tint: kind.color, animating: popped && !reduceMotion)
            }

            // Built exactly like the Walk page: the same circle, title, line and Start-size button.
            VStack(spacing: 6) {
                if showingReward, let reward = summary.reward {
                    rewardBadge(reward.badge, size: 62)
                    Text(reward.badge.title)
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(reward.badge.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(reward.badge.line)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                } else {
                    progressRing
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(summary.todayMinutes) of \(summary.goal) minutes today")
                    Text("\(kind.title) done")
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(kind.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(statLine)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Button(showingReward ? "Next" : "Done") { tapped() }
                    .buttonStyle(TintedButtonStyle(tint: tint))
                    .padding(.top, 4)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scaleEffect(popped ? 1 : 0.9)
            .opacity(popped ? 1 : 0)
        }
        .background(GlowBackground(colors: [tint, tint.opacity(0.5), .clear], strength: 1.1))
        .onTapGesture { tapped() }
        .accessibilityAction(named: "Close") { close() }
        .task(id: "\(showingReward)-\(scenePhase == .active)") {
            if !popped {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { popped = true }
                if !reduceMotion {
                    withAnimation(.easeInOut(duration: 1.6).delay(0.6).repeatForever(autoreverses: false)) { shine = true }
                }
            }
            opened = .now
            // Wrist down: wait. The count starts again when you look.
            guard scenePhase == .active else { return }
            if showingReward {
                try? await Task.sleep(for: .seconds(Self.rewardSeconds))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.4)) { showingReward = false }
            } else {
                try? await Task.sleep(for: .seconds(Self.seconds))
                guard !Task.isCancelled else { return }
                close()
            }
        }
    }

    /// From the reward, on to the summary. From the summary, close.
    private func tapped() {
        if showingReward {
            withAnimation(.easeInOut(duration: 0.4)) { showingReward = false }
        } else {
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

    /// This walk: "12 min · 0.84 mi". The circle shows today's total.
    private var statLine: String {
        var parts = [Format.minutes(summary.record.activeSeconds)]
        if kind.tracksDistance { parts.append(Format.distance(summary.record.distanceMeters, metric: model.metric)) }
        return parts.joined(separator: " · ")
    }

    /// The Walk page's 62 point glass circle. Its edge fills toward today's goal, with the minutes inside.
    private var progressRing: some View {
        let progress = min(1, Double(summary.todayMinutes) / Double(max(1, summary.goal)))
        return ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle().strokeBorder(kind.color.opacity(0.35), lineWidth: 1)
            Circle()
                .inset(by: 1.5)
                .trim(from: 0, to: popped ? max(0.01, progress) : 0)
                .stroke(kind.color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: kind.color.opacity(0.7), radius: 3)
                .animation(.easeOut(duration: 1).delay(0.2), value: popped)
            Text("\(summary.todayMinutes)")
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundStyle(kind.color)
                .minimumScaleFactor(0.6)
                .padding(8)
        }
        .frame(width: 62, height: 62)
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
