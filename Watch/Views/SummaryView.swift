import SwiftUI

/// After a session: a reward if one was unlocked, otherwise a short summary.
struct SummaryView: View {
    let summary: WatchModel.Summary
    @Environment(WatchModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var popped = false
    @State private var shine = false

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if let reward = summary.reward {
                    rewardBadge(reward.badge)
                    Text("NEW REWARD").font(.caption2.weight(.bold)).tracking(2).foregroundStyle(.secondary)
                    Text(reward.badge.title).font(.title3.weight(.heavy)).foregroundStyle(reward.badge.color)
                    Text(reward.badge.line).font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
                    if model.selectedDogs.count > 1 {
                        Text("Earned by \(reward.dogName)").font(.caption2).foregroundStyle(.secondary)
                    }
                } else {
                    Text("\(summary.record.kind.title) complete").font(.headline)
                    progressRing
                    Text(summary.quip).font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    stat(Format.minutes(summary.record.activeSeconds), "Time")
                    if summary.record.kind.tracksDistance {
                        stat(Format.distance(summary.record.distanceMeters, metric: model.metric), "Distance")
                    }
                }
                .padding(.top, 4)

                Button("Done") { withAnimation { model.summary = nil } }
                    .buttonStyle(TintedButtonStyle(tint: summary.reward?.badge.color ?? summary.record.kind.color))
                    .padding(.top, 4)
            }
            .padding(.horizontal, 6)
            .opacity(popped ? 1 : 0)
        }
        .background(GlowBackground(colors: [summary.reward?.badge.color ?? summary.record.kind.color, .clear, .clear], strength: 1.1))
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { popped = true }
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.6).delay(0.6).repeatForever(autoreverses: false)) { shine = true }
        }
    }

    private func rewardBadge(_ badge: Badge) -> some View {
        ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle().strokeBorder(badge.color.opacity(0.6), lineWidth: 1.5)
            Image(systemName: badge.symbol)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(badge.color)
            // A soft light sweeping across the badge.
            Rectangle()
                .fill(.white.opacity(0.25))
                .frame(width: 18)
                .blur(radius: 6)
                .rotationEffect(.degrees(20))
                .offset(x: shine ? 70 : -70)
        }
        .frame(width: 84, height: 84)
        .clipShape(Circle())
        .shadow(color: badge.color.opacity(0.45), radius: 14)
        .scaleEffect(popped ? 1 : 0.4)
        .rotationEffect(.degrees(popped ? 0 : -12))
        .accessibilityHidden(true)
    }

    private var progressRing: some View {
        let progress = min(1, Double(summary.todayMinutes) / Double(max(1, summary.goal)))
        return ZStack {
            Circle().stroke(summary.record.kind.color.opacity(0.2), lineWidth: 9)
            Circle()
                .trim(from: 0, to: popped ? progress : 0)
                .stroke(summary.record.kind.color, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 1).delay(0.2), value: popped)
            VStack(spacing: 0) {
                Text("\(summary.todayMinutes)").font(.title3.weight(.heavy))
                Text("of \(summary.goal) min").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(width: 80, height: 80)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.todayMinutes) of \(summary.goal) minutes today")
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.footnote.weight(.bold))
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .glassCard(radius: 14)
    }
}
