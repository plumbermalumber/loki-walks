import SwiftUI

/// A round, icon-only button. On tap, the icon bounces, a soft ring ripples out,
/// and (if given) a little emoji floats up and fades, like a tiny "noted".
struct RoundIconButton: View {
    let symbol: String
    let tint: Color
    let label: String
    var size: CGFloat = 44
    /// Draws LOKI's own poop icon instead of the symbol (SF Symbols doesn't have one).
    var poop = false
    /// An SF Symbol (or "poop") that floats up from the button on each tap.
    var floater: String? = nil
    /// Apple Watch Double Tap (pinch twice) presses this button.
    var doubleTap = false
    /// Goes up when the same thing was logged another way (a wrist flick, the iPhone), so the
    /// button gives the same bounce and floating icon as a tap.
    var pulse = 0
    var action: () -> Void

    @State private var taps = 0
    @State private var ripple = false
    @State private var floaters: [Floater] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Floater: Identifiable {
        let id = UUID()
        let drift: CGFloat
        var up = false
    }

    var body: some View {
        Button {
            celebrate()
            action()
        } label: {
            ZStack {
                Circle()
                    .stroke(tint.opacity(ripple ? 0 : 0.6), lineWidth: 2)
                    .scaleEffect(ripple ? 1.35 : 1)
                Group {
                    if poop {
                        PoopShape()
                            .fill(tint)
                            .frame(width: size * 0.4, height: size * 0.38)
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: size * 0.38, weight: .bold))
                            .foregroundStyle(tint)
                    }
                }
                .symbolEffect(.bounce, value: taps)
                .modifier(EmojiHop(trigger: taps, enabled: poop && !reduceMotion))
                .frame(width: size, height: size)
                .glassCircle(tint: tint, fallback: tint.opacity(0.18))
                .overlay(Circle().strokeBorder(tint.opacity(0.4)))
                ForEach(floaters) { f in
                    Group {
                        if floater == "poop" {
                            PoopShape().fill(tint).frame(width: size * 0.22, height: size * 0.2)
                        } else {
                            Image(systemName: floater ?? "").font(.system(size: size * 0.24, weight: .bold)).foregroundStyle(tint)
                        }
                    }
                        .offset(x: f.drift, y: f.up ? -size * 1.1 : 0)
                        .opacity(f.up ? 0 : 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(PressScaleStyle())
        .modifier(DoubleTapShortcut(enabled: doubleTap))
        .accessibilityLabel(label)
        .onChange(of: pulse) { _, _ in celebrate() }
    }

    /// The bounce, ripple and floating icon of a press.
    private func celebrate() {
        taps += 1
        guard !reduceMotion else { return }
        ripple = false
        withAnimation(.easeOut(duration: 0.6)) { ripple = true }
        if floater != nil { launchFloater() }
    }

    private func launchFloater() {
        let f = Floater(drift: CGFloat.random(in: -10...10))
        floaters.append(f)
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.9)) {
                if let i = floaters.firstIndex(where: { $0.id == f.id }) { floaters[i].up = true }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { floaters.removeAll { $0.id == f.id } }
    }
}

/// A quick squash-and-hop for emoji icons (SF Symbol bounce doesn't apply to emoji).
private struct EmojiHop: ViewModifier {
    let trigger: Int
    let enabled: Bool
    @State private var hop = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: hop ? 1.15 : 1, y: hop ? 0.85 : 1, anchor: .bottom)
            .offset(y: hop ? -3 : 0)
            .onChange(of: trigger) { _, _ in
                guard enabled else { return }
                withAnimation(.spring(response: 0.18, dampingFraction: 0.5)) { hop = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { hop = false }
                }
            }
    }
}

/// Puts Double Tap right on the Button itself (watchOS 11 and later), where the system looks for it.
private struct DoubleTapShortcut: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        #if os(watchOS)
        if enabled, #available(watchOS 11.0, *) {
            content.handGestureShortcut(.primaryAction)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Shrinks slightly while pressed.
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// LOKI's poop icon: a soft three-tier swirl with a little curl on top, drawn so it
/// takes the same color as every other icon (no face, no brown).
struct PoopShape: Shape {
    func path(in r: CGRect) -> Path {
        func box(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> CGRect {
            CGRect(x: r.minX + r.width * x0, y: r.minY + r.height * y0,
                   width: r.width * (x1 - x0), height: r.height * (y1 - y0))
        }
        var p = Path()
        p.addRoundedRect(in: box(0.02, 0.66, 0.98, 1.0), cornerSize: CGSize(width: r.width * 0.2, height: r.height * 0.17))
        p.addRoundedRect(in: box(0.14, 0.40, 0.86, 0.74), cornerSize: CGSize(width: r.width * 0.18, height: r.height * 0.17))
        p.addRoundedRect(in: box(0.28, 0.16, 0.72, 0.46), cornerSize: CGSize(width: r.width * 0.15, height: r.height * 0.15))
        // The little curl on top.
        p.move(to: CGPoint(x: r.minX + r.width * 0.44, y: r.minY + r.height * 0.2))
        p.addQuadCurve(to: CGPoint(x: r.minX + r.width * 0.62, y: r.minY),
                       control: CGPoint(x: r.minX + r.width * 0.38, y: r.minY + r.height * 0.02))
        p.addQuadCurve(to: CGPoint(x: r.minX + r.width * 0.6, y: r.minY + r.height * 0.2),
                       control: CGPoint(x: r.minX + r.width * 0.56, y: r.minY + r.height * 0.1))
        p.closeSubpath()
        return p
    }
}
