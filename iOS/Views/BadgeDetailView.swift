import SwiftUI

/// How each badge moves on its detail card.
enum BadgeMotion {
    case bounce, spin, wiggle, float, pulse, flip, swing

    static func of(_ badge: Badge) -> BadgeMotion {
        switch badge {
        case .zoomies, .varietyPack, .newLeash, .earthDay: return .spin
        case .numberTwo, .clockwork, .multitasker, .scoopTroop, .halloween: return .wiggle
        case .firstMile, .tenMiles, .fiftyMiles, .hundredMiles, .scenicRoute, .nightPatrol, .goldenHour: return .float
        case .streak3, .streak5, .streak7, .streak30, .puppyLove, .birthday: return .pulse
        case .perfectWeek, .perfectMonth, .dogDay, .petDay, .centurion: return .flip
        case .pupparazzi, .dearDiary, .lunchBreak, .earlyBird, .doubleFeature, .weekendWarrior,
             .packLeader, .hydrantHistorian, .thanksgiving, .christmas: return .swing
        default: return .bounce
        }
    }
}

/// Tap a badge on the Rewards page to open this card.
/// Earned: the badge celebrates with its own animation and a burst of confetti.
/// Locked: it shows how to earn it, plus a different joke.
struct BadgeDetailView: View {
    let badge: Badge
    let earnedOn: Date?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var moving = false
    @State private var burst = false
    @State private var appeared = false

    private var earned: Bool { earnedOn != nil }
    private var motion: BadgeMotion { BadgeMotion.of(badge) }

    var body: some View {
        ZStack {
            GlowBackground(colors: [earned ? badge.color : .gray, (earned ? badge.color : .gray).opacity(0.4), .clear],
                           strength: earned ? 1.2 : 0.5)
            VStack(spacing: 14) {
                Spacer(minLength: 8)
                ZStack {
                    if earned && !reduceMotion { confetti }
                    medal
                        .modifier(MotionModifier(motion: motion, on: moving, slow: !earned))
                }
                .frame(height: 190)

                Text(badge.title)
                    .font(.title.weight(.heavy))
                    .foregroundStyle(earned ? badge.color : Color.primary)
                    .multilineTextAlignment(.center)

                if let earnedOn {
                    Text("Earned \(earnedOn.formatted(date: .long, time: .omitted))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(badge.line)
                        .font(.title3)
                        .multilineTextAlignment(.center)
                } else {
                    Label(badge.howToEarn, systemImage: "lock.fill")
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(12)
                        .glassCard(radius: 16)
                    Text(badge.teaser)
                        .font(.title3)
                        .italic()
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                Spacer()
                Button(earned ? "Nice" : "Challenge accepted") { dismiss() }
                    .buttonStyle(TintedButtonStyle(tint: earned ? badge.color : .white))
            }
            .padding(24)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 20)
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { appeared = true }
            guard !reduceMotion else { return }
            moving = true
            withAnimation(.easeOut(duration: 1.1).delay(0.15)) { burst = true }
        }
    }

    private var medal: some View {
        ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle().strokeBorder(earned ? badge.color.opacity(0.7) : Color.white.opacity(0.3),
                                  style: StrokeStyle(lineWidth: 3, dash: earned ? [] : [8, 6]))
            Image(systemName: badge.symbol)
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(earned ? badge.color : Color.secondary)
            if !earned {
                Image(systemName: "lock.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.secondary)
                    .padding(8)
                    .background(.ultraThinMaterial, in: Circle())
                    .offset(x: 54, y: 54)
            }
        }
        .frame(width: 150, height: 150)
        .shadow(color: earned ? badge.color.opacity(0.5) : .clear, radius: 24)
        .saturation(earned ? 1 : 0)
        .accessibilityHidden(true)
    }

    /// A one-time burst of little dots in the badge's color family.
    private var confetti: some View {
        let colors: [Color] = [badge.color, .lokiButter, .lokiMint, .lokiSky, .lokiLilac, .lokiPeach]
        return ZStack {
            ForEach(0..<18, id: \.self) { i in
                let angle = Double(i) / 18 * 2 * .pi
                let distance: CGFloat = burst ? CGFloat(110 + (i % 3) * 22) : 0
                Circle()
                    .fill(colors[i % colors.count])
                    .frame(width: CGFloat(6 + (i % 3) * 3), height: CGFloat(6 + (i % 3) * 3))
                    .offset(x: CGFloat(cos(angle)) * distance, y: CGFloat(sin(angle)) * distance)
                    .opacity(burst ? 0 : 1)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The looping movement for each kind of badge. Locked badges move slower.
private struct MotionModifier: ViewModifier {
    let motion: BadgeMotion
    let on: Bool
    let slow: Bool

    func body(content: Content) -> some View {
        let speed = slow ? 0.5 : 1.0
        switch motion {
        case .bounce:
            content
                .offset(y: on ? -14 : 0)
                .animation(.easeInOut(duration: 0.45).speed(speed).repeatForever(autoreverses: true), value: on)
        case .spin:
            content
                .rotationEffect(.degrees(on ? 360 : 0))
                .animation(.linear(duration: 3).speed(speed).repeatForever(autoreverses: false), value: on)
        case .wiggle:
            content
                .rotationEffect(.degrees(on ? 8 : -8))
                .animation(.easeInOut(duration: 0.14).speed(speed).repeatForever(autoreverses: true), value: on)
        case .float:
            content
                .offset(y: on ? -10 : 10)
                .animation(.easeInOut(duration: 1.8).speed(speed).repeatForever(autoreverses: true), value: on)
        case .pulse:
            content
                .scaleEffect(on ? 1.12 : 1)
                .animation(.easeInOut(duration: 0.7).speed(speed).repeatForever(autoreverses: true), value: on)
        case .flip:
            content
                .rotation3DEffect(.degrees(on ? 360 : 0), axis: (x: 0, y: 1, z: 0))
                .animation(.easeInOut(duration: 2.4).speed(speed).repeatForever(autoreverses: false), value: on)
        case .swing:
            content
                .rotationEffect(.degrees(on ? 14 : -14), anchor: .top)
                .animation(.easeInOut(duration: 1.1).speed(speed).repeatForever(autoreverses: true), value: on)
        }
    }
}
