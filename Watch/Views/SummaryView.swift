import SwiftUI
import WatchKit

/// After a session: a reward first if one was unlocked (about 4 seconds, or tap Next), then
/// always the summary, which closes itself after 10 seconds. The count runs whether or not you're
/// looking, so lowering your wrist never leaves it waiting. Tap anywhere, or Done, to close sooner.
/// The two look nothing alike: the reward has rays of light behind the badge, drawn the same way
/// (and in the same theme color) as in Rewards on the iPhone; the summary plays one of the 8-bit shows.
struct SummaryView: View {
    let summary: WatchModel.Summary
    @Environment(WatchModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue
    @State private var popped = false
    @State private var shine = false
    /// The summary's ring fills once the summary shows (not while the reward is up).
    @State private var ringFilled = false
    /// When the current part (reward or summary) started, and when it ends on its own.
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

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .loki }
    private var accent: Color { theme.accent }
    /// The badge's color in Rewards on the iPhone (it follows the theme there too).
    private var badgeColor: Color { summary.reward.map { $0.badge.themeColor(in: theme) } ?? accent }
    private var tint: Color { showingReward ? badgeColor : accent }
    private var limit: Double { showingReward ? Self.rewardSeconds : Self.seconds }

    var body: some View {
        ZStack {
            if showingReward {
                RewardBurst(tint: badgeColor)
                    .transition(.opacity)
            } else {
                // 8-bit fun across the whole screen. Characters wrap from one edge to the other.
                ScreenRomp(style: romp, tint: accent, animating: !reduceMotion)
                    .transition(.opacity)
            }

            content
                .id(showingReward)
                .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.85)),
                                        removal: .opacity.combined(with: .scale(scale: 1.1))))
        }
        .background(GlowBackground(colors: [tint, tint.opacity(0.5), .clear], strength: 1.1))
        .animation(.easeInOut(duration: 0.45), value: tint)
        .onTapGesture { tapped() }
        .accessibilityAction(named: "Close") { close() }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { popped = true }
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 1.6).delay(0.6).repeatForever(autoreverses: false)) { shine = true }
            }
        }
        // The count keeps going with the wrist down. If the watch slept through the end,
        // it moves on the moment you look again.
        .task(id: showingReward) {
            opened = .now
            if !showingReward {
                try? await Task.sleep(for: .seconds(0.3))
                withAnimation(.easeOut(duration: 1)) { ringFilled = true }
            }
            let ends = opened.addingTimeInterval(limit)
            while !Task.isCancelled, Date() < ends {
                try? await Task.sleep(for: .seconds(min(0.5, max(0.05, ends.timeIntervalSinceNow))))
            }
            guard !Task.isCancelled else { return }
            advance(from: showingReward)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, Date().timeIntervalSince(opened) >= limit { advance(from: showingReward) }
        }
    }

    /// The reward or the summary, whichever is up.
    private var content: some View {
            VStack(spacing: 5) {
                if showingReward, let reward = summary.reward {
                    rewardBadge(reward.badge, size: 66)
                    NewBadgeTag(tint: badgeColor, compact: true)
                    Text(reward.badge.title)
                        .font(.system(.title3, design: .rounded).weight(.heavy))
                        .foregroundStyle(badgeColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(reward.dogName)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    progressRing
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(summary.todayMinutes) of \(summary.goal) minutes today")
                    Text("\(kind.title) done")
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(statLine)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                // The seconds left, so it's clear it closes on its own.
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let left = max(0, Int((limit - context.date.timeIntervalSince(opened)).rounded(.up)))
                    Button(showingReward ? "Next" : "Done (\(left))") { tapped() }
                        .buttonStyle(TintedButtonStyle(tint: tint))
                        .monospacedDigit()
                        // A second way to close right as the count hits zero, in case the
                        // background timer gets held up by the watch.
                        .onChange(of: left) { _, now in if now == 0 { advance(from: showingReward) } }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scaleEffect(popped ? 1 : 0.9)
            .opacity(popped ? 1 : 0)
    }

    /// Time's up: from the reward on to the summary, from the summary closed.
    /// `stage` is the step the caller saw (reward or summary), so two timers firing together
    /// can't skip the summary.
    private func advance(from stage: Bool) {
        guard stage == showingReward else { return }
        if showingReward {
            WKInterfaceDevice.current().play(.click)
            withAnimation(.easeInOut(duration: 0.45)) { showingReward = false }
        } else {
            close()
        }
    }

    /// From the reward, on to the summary. From the summary, close.
    private func tapped() { advance(from: showingReward) }

    private func close() {
        guard model.summary != nil else { return }
        withAnimation { model.summary = nil }
    }

    /// The badge as it looks in Rewards on the iPhone, with a thin ring that empties as the
    /// reward's few seconds run down.
    private func rewardBadge(_ badge: Badge, size: CGFloat) -> some View {
        let color = badge.themeColor(in: theme)
        return ZStack {
            Circle().fill(.ultraThinMaterial)
            BadgeIcon(badge: badge, earned: true, size: size * 0.9, color: color)
            Rectangle()
                .fill(.white.opacity(0.25))
                .frame(width: size * 0.22)
                .blur(radius: 6)
                .rotationEffect(.degrees(20))
                .offset(x: shine ? size : -size)
                .frame(width: size, height: size)
                .clipShape(Circle())
            TimelineView(.animation(minimumInterval: 1 / 15, paused: reduceMotion)) { context in
                let left = max(0, 1 - context.date.timeIntervalSince(opened) / Self.rewardSeconds)
                Circle()
                    .inset(by: -3)
                    .trim(from: 0, to: left)
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: size, height: size)
        .shadow(color: color.opacity(0.5), radius: 12)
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
            Circle().strokeBorder(accent.opacity(0.35), lineWidth: 1)
            Circle()
                .inset(by: 1.5)
                .trim(from: 0, to: ringFilled ? max(0.01, progress) : 0)
                .stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: accent.opacity(0.7), radius: 3)
            Text("\(summary.todayMinutes)")
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundStyle(accent)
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
                        .buttonStyle(TintedButtonStyle(tint: AppTheme.currentAccent))
                    Button("Poop") { model.answerPotty([.poop]) }
                        .buttonStyle(TintedButtonStyle(tint: AppTheme.currentAccent))
                }
                Button("Both") { model.answerPotty([.pee, .poop]) }
                    .buttonStyle(TintedButtonStyle(tint: AppTheme.currentAccent))
                Button("No, all good") { model.answerPotty([]) }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 6)
        }
        .background(GlowBackground(colors: [AppTheme.currentAccent, .clear, .clear], strength: 1.0))
    }
}
