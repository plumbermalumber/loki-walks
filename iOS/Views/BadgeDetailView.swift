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

/// The looping movement for each kind of badge. Locked badges move slower.
struct MotionModifier: ViewModifier {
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

/// Tap a badge: a small bubble points at it, with the badge moving and what it means.
struct BadgeBubble: View {
    let badge: Badge
    let earnedOn: Date?
    var art: Image? = nil
    var artIsCutout = false
    var color: Color? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var moving = false

    private var earned: Bool { earnedOn != nil }

    var body: some View {
        VStack(spacing: 8) {
            BadgeIcon(badge: badge, earned: earned, size: 84, art: art, artIsCutout: artIsCutout,
                      color: color, showsEmblem: false)
            Text(badge.title).font(.headline).foregroundStyle(earned ? (color ?? badge.color) : Color.primary)
            Text(earnedOn.map { "Earned \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "Locked")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(earned ? badge.line : badge.teaser)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            if !earned {
                Label(badge.howToEarn, systemImage: "lock.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.center)
        .padding(16)
        .frame(width: 280)
        .onAppear { moving = !reduceMotion }
        .accessibilityElement(children: .combine)
    }
}

/// A soft light that sweeps across an earned badge every few seconds.
struct BadgeShine: View {
    let delay: Double
    @State private var sweep = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LinearGradient(colors: [.clear, .white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
            .frame(width: 26)
            .rotationEffect(.degrees(20))
            .offset(x: sweep ? 160 : -160)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 4.5).delay(delay).repeatForever(autoreverses: false)) { sweep = true }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
