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

/// Tap a badge: a card pops up from the page, shows the badge moving, then flips over
/// like a trading card to reveal what it means. Tap the card to flip it back, tap outside to close.
struct BadgeFlipCard: View {
    let badge: Badge
    let earnedOn: Date?
    var onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flipped = false
    @State private var moving = false
    @State private var shown = false

    private var earned: Bool { earnedOn != nil }
    private var tint: Color { earned ? badge.color : .gray }

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.55 : 0)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityLabel("Close")
                .accessibilityAddTraits(.isButton)

            ZStack {
                front
                    .opacity(flipped ? 0 : 1)
                back
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                    .opacity(flipped ? 1 : 0)
            }
            .frame(width: 290, height: 380)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(tint.opacity(0.5), lineWidth: 1.5))
            .shadow(color: tint.opacity(earned ? 0.45 : 0.15), radius: 30)
            .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .scaleEffect(shown ? 1 : 0.6)
            .opacity(shown ? 1 : 0)
            .onTapGesture { withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { flipped.toggle() } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
            .accessibilityHint("Double tap to flip the card.")
        }
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { shown = true }
            moving = !reduceMotion
            // Flip to the meaning after a beat, so it reads like turning over a card.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { flipped = true }
            }
        }
    }

    private var front: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().fill(tint.opacity(0.16))
                Circle().strokeBorder(tint.opacity(0.6), style: StrokeStyle(lineWidth: 2.5, dash: earned ? [] : [7, 5]))
                Image(systemName: badge.symbol)
                    .font(.system(size: 60, weight: .semibold))
                    .foregroundStyle(earned ? badge.color : Color.secondary)
            }
            .frame(width: 140, height: 140)
            .modifier(MotionModifier(motion: BadgeMotion.of(badge), on: moving, slow: !earned))
            Text(badge.title)
                .font(.title2.weight(.heavy))
                .foregroundStyle(earned ? badge.color : Color.primary)
                .multilineTextAlignment(.center)
            Text(earned ? "Earned" : "Locked")
                .font(.caption.weight(.bold))
                .tracking(2)
                .foregroundStyle(.secondary)
        }
        .padding(24)
    }

    private var back: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: badge.symbol).foregroundStyle(tint)
                Text(badge.title).font(.headline)
                Spacer()
            }
            if let earnedOn {
                Text(badge.line).font(.title3.weight(.semibold))
                Spacer()
                Label("Earned \(earnedOn.formatted(date: .long, time: .omitted))", systemImage: "checkmark.seal.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(badge.color)
            } else {
                Text(badge.teaser).font(.title3.weight(.semibold))
                Spacer()
                Label(badge.howToEarn, systemImage: "lock.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text("Tap to flip")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
        }
        .padding(24)
    }

    private var accessibilityText: String {
        if let earnedOn {
            return "\(badge.title), earned \(earnedOn.formatted(date: .long, time: .omitted)). \(badge.line)"
        }
        return "\(badge.title), locked. \(badge.howToEarn) \(badge.teaser)"
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.2)) { shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: onClose)
    }
}

/// Tap a badge: a small bubble points at it, with the badge moving and what it means.
struct BadgeBubble: View {
    let badge: Badge
    let earnedOn: Date?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var moving = false

    private var earned: Bool { earnedOn != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill((earned ? badge.color : .gray).opacity(0.18))
                    Image(systemName: badge.symbol)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(earned ? badge.color : Color.secondary)
                }
                .frame(width: 48, height: 48)
                .modifier(MotionModifier(motion: BadgeMotion.of(badge), on: moving, slow: !earned))
                VStack(alignment: .leading, spacing: 2) {
                    Text(badge.title).font(.headline).foregroundStyle(earned ? badge.color : Color.primary)
                    Text(earnedOn.map { "Earned \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "Locked")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            Text(earned ? badge.line : badge.teaser)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            if !earned {
                Label(badge.howToEarn, systemImage: "lock.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(width: 280, alignment: .leading)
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
