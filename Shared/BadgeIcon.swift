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
    /// The badge's color in the chosen theme. Defaults to the badge's own color.
    var color: Color? = nil
    /// The small symbol pinned to the corner. Hidden in the badge's pop-up.
    var showsEmblem = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var on = false

    private var hue: Color { color ?? badge.color }
    private var tint: Color { earned ? hue : .gray }

    @ViewBuilder
    private var base: some View {
        if let art, artIsCutout {
            art.resizable().scaledToFit()
                .frame(width: size * 0.66, height: size * 0.66)
                .grayscale(earned ? 0 : 1)
                .opacity(earned ? 1 : 0.6)
                .shadow(color: earned ? hue.opacity(0.6) : .clear, radius: 4)
        } else if let art {
            art.resizable().scaledToFill()
                .frame(width: size * 0.8, height: size * 0.8)
                .clipShape(Circle())
                .grayscale(earned ? 0 : 1)
                .opacity(earned ? 1 : 0.6)
        } else {
            Image(systemName: badge.dogBase)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(earned ? hue : Color.secondary)
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(earned ? 0.18 : 0.06))
            Circle()
                .strokeBorder(tint.opacity(earned ? 0.55 : 0.3), style: StrokeStyle(lineWidth: max(1.5, size / 40), dash: earned ? [] : [4, 3]))
            // A little extra flourish of its own, so no two badges move alike.
            if earned {
                BadgeAccent(style: badge.accent, color: hue, on: on, size: size)
            }
            base
                .modifier(DogMove(move: badge.dogMove, on: on, gentle: !lively || !earned, size: size))
            if showsEmblem {
            Image(systemName: badge.symbol)
                .font(.system(size: size * 0.2, weight: .bold))
                .foregroundStyle(earned ? Color.white : Color.secondary)
                .frame(width: size * 0.36, height: size * 0.36)
                .background(Circle().fill(earned ? hue.opacity(0.9) : Color.gray.opacity(0.35)))
                .overlay(Circle().strokeBorder(.black.opacity(0.25), lineWidth: 1))
                .modifier(EmblemMove(move: badge.emblemMove, on: on, gentle: !lively || !earned))
                .offset(x: size * 0.32, y: -size * 0.32)
            }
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

/// A flourish around an earned badge: a ripple, an orbiting spark, twinkles, or a breathing glow.
enum AccentStyle: CaseIterable {
    case ripple, orbit, twinkle, glow
}

private struct BadgeAccent: View {
    let style: AccentStyle
    let color: Color
    let on: Bool
    let size: CGFloat

    var body: some View {
        let a: CGFloat = on ? 1 : 0
        switch style {
        case .ripple:
            Circle()
                .stroke(color.opacity(0.6 * (1 - a)), lineWidth: 2)
                .scaleEffect(0.8 + 0.35 * a)
                .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false), value: on)
        case .orbit:
            Circle()
                .fill(color)
                .frame(width: size * 0.07, height: size * 0.07)
                .offset(y: -size * 0.46)
                .rotationEffect(.degrees(360 * a))
                .animation(.linear(duration: 3.2).repeatForever(autoreverses: false), value: on)
        case .twinkle:
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: "sparkle")
                        .font(.system(size: size * (0.1 + 0.03 * CGFloat(i))))
                        .foregroundStyle(color)
                        .offset(x: size * [-0.36, 0.38, -0.3][i], y: size * [-0.3, 0.28, 0.34][i])
                        .opacity(on ? (i == 1 ? 0.2 : 1) : (i == 1 ? 1 : 0.2))
                        .animation(.easeInOut(duration: 0.9 + 0.3 * Double(i)).repeatForever(autoreverses: true), value: on)
                }
            }
        case .glow:
            Circle()
                .fill(color.opacity(0.35))
                .blur(radius: size * 0.12)
                .scaleEffect(0.7 + 0.2 * a)
                .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: on)
        }
    }
}

enum EmblemMoveStyle: CaseIterable {
    case twinkle, spin, bob, pop, sway
}

extension Badge {
    private var order: Int { Badge.allCases.firstIndex(of: self) ?? 0 }

    /// Paired with the dog's move, every badge's combination is different, even without the emblem.
    var accent: AccentStyle {
        let styles = AccentStyle.allCases
        return styles[(order / DogMoveStyle.allCases.count + order) % styles.count]
    }

    /// Each badge gets its own color, picked from the chosen theme's family of colors,
    /// spread out so neighbors never look alike.
    func themeColor(in theme: AppTheme) -> Color {
        let spread = (Double(order) * 0.618_034).truncatingRemainder(dividingBy: 1)
        let (center, span, saturation): (Double, Double, Double) = {
            switch theme {
            case .loki, .photo: return (0.45, 1.0, 0.45)
            case .sunset: return (0.06, 0.22, 0.55)
            case .ocean: return (0.52, 0.32, 0.45)
            case .lavender: return (0.78, 0.3, 0.4)
            case .mono: return (0.6, 0.1, 0.08)
            }
        }()
        var h = center + (spread - 0.5) * span
        h = h.truncatingRemainder(dividingBy: 1)
        if h < 0 { h += 1 }
        let brightness = theme == .mono ? 0.7 + 0.25 * spread : 0.95
        return Color(hue: h, saturation: saturation, brightness: brightness)
    }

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
