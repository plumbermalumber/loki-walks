import SwiftUI

/// After a session: a reward if one was unlocked, otherwise a short summary.
/// Closes itself after 10 seconds (the ring around the edge counts down). Tap anywhere to close sooner.
struct SummaryView: View {
    let summary: WatchModel.Summary
    @Environment(WatchModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var popped = false
    @State private var shine = false
    @State private var countdown = false

    private static let seconds = 10.0
    private var tint: Color { summary.reward?.badge.color ?? summary.record.kind.color }

    var body: some View {
        ZStack {
            // Countdown ring hugging the screen's edge, rounded corners included.
            GeometryReader { geo in
                let inset: CGFloat = 2
                RoundedRectangle(cornerRadius: ScreenShape.cornerRadius(for: geo.size) - inset, style: .continuous)
                    .trim(from: 0, to: countdown ? 0 : 1)
                    .stroke(tint.opacity(0.7), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .padding(inset)
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)

            VStack(spacing: 5) {
                if let reward = summary.reward {
                    rewardBadge(reward.badge)
                    Text(reward.badge.title)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(reward.badge.color)
                        .multilineTextAlignment(.center)
                    Text(reward.badge.line)
                        .font(.caption2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                } else {
                    // No words here. Words are saved for badges.
                    Image(systemName: summary.record.kind.symbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(summary.record.kind.color)
                        .symbolEffect(.bounce, value: popped)
                        .accessibilityLabel("\(summary.record.kind.title) complete")
                    progressRing
                }
                HStack(spacing: 6) {
                    stat(Format.minutes(summary.record.activeSeconds))
                    if summary.record.kind.tracksDistance {
                        stat(Format.distance(summary.record.distanceMeters, metric: model.metric))
                    }
                }
            }
            .padding(.horizontal, 8)
            .opacity(popped ? 1 : 0)
        }
        .background(GlowBackground(colors: [tint, .clear, .clear], strength: 1.1))
        .contentShape(Rectangle())
        .onTapGesture { close() }
        .accessibilityAction(named: "Close") { close() }
        .task {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { popped = true }
            withAnimation(.linear(duration: Self.seconds)) { countdown = true }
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

    private func rewardBadge(_ badge: Badge) -> some View {
        ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle().strokeBorder(badge.color.opacity(0.6), lineWidth: 1.5)
            Image(systemName: badge.symbol)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(badge.color)
            Rectangle()
                .fill(.white.opacity(0.25))
                .frame(width: 16)
                .blur(radius: 6)
                .rotationEffect(.degrees(20))
                .offset(x: shine ? 60 : -60)
        }
        .frame(width: 68, height: 68)
        .clipShape(Circle())
        .shadow(color: badge.color.opacity(0.45), radius: 12)
        .scaleEffect(popped ? 1 : 0.4)
        .rotationEffect(.degrees(popped ? 0 : -12))
        .accessibilityHidden(true)
    }

    private var progressRing: some View {
        let progress = min(1, Double(summary.todayMinutes) / Double(max(1, summary.goal)))
        return ZStack {
            Circle().stroke(summary.record.kind.color.opacity(0.2), lineWidth: 8)
            Circle()
                .trim(from: 0, to: popped ? progress : 0)
                .stroke(summary.record.kind.color, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 1).delay(0.2), value: popped)
            VStack(spacing: 0) {
                Text("\(summary.todayMinutes)").font(.headline.weight(.heavy))
                Text("/ \(summary.goal)").font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .frame(width: 66, height: 66)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.todayMinutes) of \(summary.goal) minutes today")
    }

    private func stat(_ value: String) -> some View {
        Text(value)
            .font(.caption.weight(.bold))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .glassCard(radius: 12)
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
