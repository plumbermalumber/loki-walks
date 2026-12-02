import SwiftUI

/// Every badge is a dog (or paw) wearing its own little emblem, and every badge
/// moves in its own way: the dog does one move and the emblem does another,
/// and no two badges share the same pair.
struct BadgeIcon: View {
    let badge: Badge
    let earned: Bool
    let size: CGFloat
    /// Full-strength motion in the badge's bubble; a gentler version in the grid.
    var lively = true
    /// The dog's own photo. A cut-out dog moves on its own; a plain photo sits in a circle.
    /// Black and white while locked, full color once earned.
    var art: Image? = nil
    var artIsCutout = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var on = false

    private var tint: Color { earned ? badge.color : .gray }

    @ViewBuilder
    private var base: some View {
        if let art, artIsCutout {
            art.resizable().scaledToFit()
                .frame(width: size * 0.66, height: size * 0.66)
                .grayscale(earned ? 0 : 1)
                .opacity(earned ? 1 : 0.6)
                .shadow(color: earned ? badge.color.opacity(0.6) : .clear, radius: 4)
        } else if let art {
            art.resizable().scaledToFill()
                .frame(width: size * 0.8, height: size * 0.8)
                .clipShape(Circle())
                .grayscale(earned ? 0 : 1)
                .opacity(earned ? 1 : 0.6)
        } else {
            Image(systemName: badge.dogBase)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(earned ? badge.color : Color.secondary)
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(earned ? 0.18 : 0.06))
            Circle()
                .strokeBorder(tint.opacity(earned ? 0.55 : 0.3), style: StrokeStyle(lineWidth: max(1.5, size / 40), dash: earned ? [] : [4, 3]))
            base
                .modifier(DogMove(move: badge.dogMove, on: on, gentle: !lively || !earned, size: size))
            Image(systemName: badge.symbol)
                .font(.system(size: size * 0.2, weight: .bold))
                .foregroundStyle(earned ? Color.white : Color.secondary)
                .frame(width: size * 0.36, height: size * 0.36)
                .background(Circle().fill(earned ? badge.color.opacity(0.9) : Color.gray.opacity(0.35)))
                .overlay(Circle().strokeBorder(.black.opacity(0.25), lineWidth: 1))
                .modifier(EmblemMove(move: badge.emblemMove, on: on, gentle: !lively || !earned))
                .offset(x: size * 0.32, y: -size * 0.32)
        }
        .frame(width: size, height: size)
        .onAppear {
            // Only earned badges move. Locked ones stay still until they're won.
            guard earned, !reduceMotion else { return }
            DispatchQueue.main.async { on = true }
        }
        .accessibilityHidden(true)
    }
}

enum DogMoveStyle: CaseIterable {
    case bounce, wag, sniff, hop, spin, wiggle, float, pulse, flip, swing, zoom, roll, breathe, peek, shake, tilt
}

enum EmblemMoveStyle: CaseIterable {
    case twinkle, spin, bob, pop, sway
}

extension Badge {
    private var order: Int { Badge.allCases.firstIndex(of: self) ?? 0 }

    /// The dog does this move. Paired with the emblem move, every badge's pair is different.
    var dogMove: DogMoveStyle {
        let moves = DogMoveStyle.allCases
        return moves[order % moves.count]
    }

    var emblemMove: EmblemMoveStyle {
        let moves = EmblemMoveStyle.allCases
        return moves[(order / DogMoveStyle.allCases.count + order) % moves.count]
    }

    /// The dog itself, or a paw for streaks and logging habits.
    var dogBase: String {
        switch self {
        case .streak3, .streak5, .streak7, .streak30, .streak100, .streak365, .perfectWeek, .perfectMonth,
             .pupparazzi, .dearDiary, .clockwork, .firstSteps:
            return "pawprint.fill"
        default:
            return "dog.fill"
        }
    }
}

private struct DogMove: ViewModifier {
    let move: DogMoveStyle
    let on: Bool
    let gentle: Bool
    let size: CGFloat

    func body(content: Content) -> some View {
        let k: CGFloat = gentle ? 0.4 : 1
        let speed: Double = gentle ? 0.6 : 1
        let a: CGFloat = on ? 1 : 0
        switch move {
        case .bounce:
            content.offset(y: -size * 0.08 * a * k)
                .animation(.easeInOut(duration: 0.45).speed(speed).repeatForever(autoreverses: true), value: on)
        case .wag:
            content.rotationEffect(.degrees(12 * a * k), anchor: .bottomLeading)
                .animation(.easeInOut(duration: 0.12).speed(speed).repeatForever(autoreverses: true), value: on)
        case .sniff:
            content.offset(x: size * 0.05 * a * k).rotationEffect(.degrees(-6 * a * k))
                .animation(.easeInOut(duration: 0.3).speed(speed).repeatForever(autoreverses: true), value: on)
        case .hop:
            content.offset(y: -size * 0.14 * a * k).scaleEffect(x: 1 - 0.05 * a * k, y: 1 + 0.08 * a * k, anchor: .bottom)
                .animation(.spring(response: 0.35, dampingFraction: 0.45).speed(speed).repeatForever(autoreverses: true), value: on)
        case .spin:
            content.rotationEffect(.degrees(360 * a))
                .animation(.linear(duration: gentle ? 8 : 3).repeatForever(autoreverses: false), value: on)
        case .wiggle:
            content.rotationEffect(.degrees(9 * a * k))
                .animation(.easeInOut(duration: 0.09).speed(speed).repeatForever(autoreverses: true), value: on)
        case .float:
            content.offset(y: -size * 0.07 * a * k)
                .animation(.easeInOut(duration: 1.8).speed(speed).repeatForever(autoreverses: true), value: on)
        case .pulse:
            content.scaleEffect(1 + 0.14 * a * k)
                .animation(.easeInOut(duration: 0.6).speed(speed).repeatForever(autoreverses: true), value: on)
        case .flip:
            content.rotation3DEffect(.degrees(40 * a * k), axis: (x: 0, y: 1, z: 0))
                .animation(.easeInOut(duration: 1.3).speed(speed).repeatForever(autoreverses: true), value: on)
        case .swing:
            content.rotationEffect(.degrees(14 * a * k), anchor: .top)
                .animation(.easeInOut(duration: 1).speed(speed).repeatForever(autoreverses: true), value: on)
        case .zoom:
            content.offset(x: size * 0.08 * a * k).scaleEffect(x: 1 + 0.08 * a * k, y: 1, anchor: .leading)
                .animation(.easeInOut(duration: 0.25).speed(speed).repeatForever(autoreverses: true), value: on)
        case .roll:
            content.rotationEffect(.degrees(-360 * a)).offset(x: size * 0.04 * a * k)
                .animation(.easeInOut(duration: gentle ? 7 : 2.8).repeatForever(autoreverses: true), value: on)
        case .breathe:
            content.scaleEffect(1 + 0.08 * a * k).opacity(1 - 0.2 * a * k)
                .animation(.easeInOut(duration: 2.2).speed(speed).repeatForever(autoreverses: true), value: on)
        case .peek:
            content.offset(y: size * 0.1 * a * k).scaleEffect(1 - 0.08 * a * k)
                .animation(.easeInOut(duration: 1.2).speed(speed).repeatForever(autoreverses: true), value: on)
        case .shake:
            content.offset(x: size * 0.035 * a * k)
                .animation(.easeInOut(duration: 0.07).speed(speed).repeatForever(autoreverses: true), value: on)
        case .tilt:
            content.rotationEffect(.degrees(-16 * a * k), anchor: .center)
                .animation(.easeInOut(duration: 1.4).speed(speed).repeatForever(autoreverses: true), value: on)
        }
    }
}

private struct EmblemMove: ViewModifier {
    let move: EmblemMoveStyle
    let on: Bool
    let gentle: Bool

    func body(content: Content) -> some View {
        let k: CGFloat = gentle ? 0.4 : 1
        let a: CGFloat = on ? 1 : 0
        switch move {
        case .twinkle:
            content.scaleEffect(1 + 0.18 * a * k).opacity(1 - 0.3 * a * k)
                .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: on)
        case .spin:
            content.rotationEffect(.degrees(360 * a))
                .animation(.linear(duration: gentle ? 6 : 2.5).repeatForever(autoreverses: false), value: on)
        case .bob:
            content.offset(y: -4 * a * k)
                .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: on)
        case .pop:
            content.scaleEffect(1 + 0.25 * a * k)
                .animation(.spring(response: 0.3, dampingFraction: 0.4).delay(0.8).repeatForever(autoreverses: true), value: on)
        case .sway:
            content.rotationEffect(.degrees(18 * a * k))
                .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: on)
        }
    }
}
