import SwiftUI

/// A new reward, on its own full screen, before the summary. It looks and moves just like the
/// badge in Rewards: the badge's own motion, its color in your theme, your dog's photo, a burst
/// of confetti and the badge's line. Closes on its own after a few seconds, looked at or not.
struct RewardScreen: View {
    let badge: Badge
    let dogName: String
    var art: Image? = nil
    var artIsCutout = false
    let onContinue: () -> Void

    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var moving = false
    @State private var burst = 0
    @State private var opened = Date()
    @State private var closed = false

    static let seconds = 7.0

    private var color: Color { badge.themeColor(in: AppTheme(rawValue: themeRaw) ?? .loki) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GlowBackground(colors: [color, color.opacity(0.45), .clear], strength: 1.3)
            VStack(spacing: 16) {
                Spacer(minLength: 8)
                NewBadgeTag(tint: color)
                ZStack {
                    if !reduceMotion {
                        Confetti(colors: [color, .lokiButter, .lokiMint, .lokiSky, .lokiLilac, .lokiPeach])
                            .id(burst)
                    }
                    BadgeIcon(badge: badge, earned: true, size: 190, art: art, artIsCutout: artIsCutout,
                              color: color, showsEmblem: false)
                        .shadow(color: color.opacity(0.5), radius: 26)
                        .modifier(MotionModifier(motion: BadgeMotion.of(badge), on: moving, slow: false))
                }
                .frame(height: 250)
                .scaleEffect(shown ? 1 : 0.4)
                .rotationEffect(.degrees(shown ? 0 : -14))
                Text(badge.title)
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .foregroundStyle(color)
                    .multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.6)
                Text(badge.line)
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(4).minimumScaleFactor(0.8)
                Text("Earned by \(dogName)")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 8)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let left = max(0, Int((Self.seconds - context.date.timeIntervalSince(opened)).rounded(.up)))
                    Button(action: close) {
                        Text("Continue (\(left))").font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                            .monospacedDigit()
                    }
                    .buttonStyle(TintedButtonStyle(tint: color))
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
            .opacity(shown ? 1 : 0)
        }
        .sensoryFeedback(.success, trigger: shown)
        .onAppear {
            opened = .now
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { shown = true }
            moving = !reduceMotion
        }
        // Another burst of confetti every couple of seconds.
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.2))
                burst += 1
            }
        }
        // Closes on time, whether anyone is looking or not.
        .task {
            let ends = Date().addingTimeInterval(Self.seconds)
            while !Task.isCancelled, Date() < ends {
                try? await Task.sleep(for: .seconds(min(0.5, max(0.05, ends.timeIntervalSinceNow))))
            }
            guard !Task.isCancelled else { return }
            close()
        }
        .accessibilityElement(children: .contain)
    }

    private func close() {
        guard !closed else { return }
        closed = true
        onContinue()
    }
}

/// One burst of little dots flying out from the middle, like in Rewards.
private struct Confetti: View {
    let colors: [Color]
    @State private var out = false

    var body: some View {
        ZStack {
            ForEach(0..<22, id: \.self) { i in
                let angle = Double(i) / 22 * 2 * .pi
                let distance: CGFloat = out ? CGFloat(120 + (i % 4) * 22) : 0
                Circle()
                    .fill(colors[i % colors.count])
                    .frame(width: CGFloat(6 + (i % 3) * 3), height: CGFloat(6 + (i % 3) * 3))
                    .offset(x: CGFloat(cos(angle)) * distance, y: CGFloat(sin(angle)) * distance)
                    .opacity(out ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { withAnimation(.easeOut(duration: 1.3)) { out = true } }
    }
}
