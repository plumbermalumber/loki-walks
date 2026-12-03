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

    private static let seconds = 10.0
    private var tint: Color { summary.reward?.badge.color ?? summary.record.kind.color }

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack {
                PawTrailCountdown(tint: tint, seconds: Self.seconds, start: opened, reduceMotion: reduceMotion)

                VStack(spacing: h * 0.03) {
                    if let reward = summary.reward {
                        rewardBadge(reward.badge, size: h * 0.38)
                        Text(reward.badge.title)
                            .font(.system(size: h * 0.09, weight: .heavy))
                            .foregroundStyle(reward.badge.color)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.7)
                        Text(reward.badge.line)
                            .font(.system(size: h * 0.06))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                            .minimumScaleFactor(0.8)
                    } else {
                        // No words here. Words are saved for badges.
                        SummaryScene(style: scene, tint: summary.record.kind.color,
                                     width: geo.size.width * 0.78, height: h * 0.24,
                                     animating: popped && !reduceMotion)
                            .accessibilityLabel("\(summary.record.kind.title) complete. \(scene.name)")
                        progressRing(size: h * 0.38)
                    }
                    HStack(spacing: 6) {
                        stat(Format.minutes(summary.record.activeSeconds), size: h)
                        if summary.record.kind.tracksDistance {
                            stat(Format.distance(summary.record.distanceMeters, metric: model.metric), size: h)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 8)
                .opacity(popped ? 1 : 0)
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
                Text("/ \(summary.goal)").font(.system(size: size * 0.13)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.todayMinutes) of \(summary.goal) minutes today")
    }

    private func stat(_ value: String, size h: CGFloat) -> some View {
        Text(value)
            .font(.system(size: h * 0.075, weight: .bold, design: .rounded))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .glassCard(radius: 14)
    }
}

/// The Apple Watch display has rounded corners. Apps can't read the exact radius,
/// so this estimates it from the screen size (about a quarter of the width on current models).
enum ScreenShape {
    static func cornerRadius(for size: CGSize) -> CGFloat {
        let width = min(size.width, size.height)
        guard width > 0 else { return 40 }
        return width * 0.25
    }
}
