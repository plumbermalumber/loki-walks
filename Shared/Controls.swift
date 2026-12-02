import SwiftUI

/// A round, icon-only button. On tap, the icon bounces, a soft ring ripples out,
/// and (if given) a little emoji floats up and fades, like a tiny "noted".
struct RoundIconButton: View {
    let symbol: String
    let tint: Color
    let label: String
    var size: CGFloat = 44
    /// Shown instead of the symbol, for icons SF Symbols doesn't have (like 💩).
    var emoji: String? = nil
    /// Floats up from the button on each tap.
    var floater: String? = nil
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
            taps += 1
            if !reduceMotion {
                ripple = false
                withAnimation(.easeOut(duration: 0.6)) { ripple = true }
                if floater != nil { launchFloater() }
            }
            action()
        } label: {
            ZStack {
                Circle()
                    .stroke(tint.opacity(ripple ? 0 : 0.6), lineWidth: 2)
                    .scaleEffect(ripple ? 1.35 : 1)
                Group {
                    if let emoji {
                        Text(emoji)
                            .font(.system(size: size * 0.42))
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: size * 0.38, weight: .bold))
                            .foregroundStyle(tint)
                    }
                }
                .symbolEffect(.bounce, value: taps)
                .modifier(EmojiHop(trigger: taps, enabled: emoji != nil && !reduceMotion))
                .frame(width: size, height: size)
                .background(tint.opacity(0.18), in: Circle())
                .overlay(Circle().strokeBorder(tint.opacity(0.4)))
                ForEach(floaters) { f in
                    Text(floater ?? "")
                        .font(.system(size: size * 0.32))
                        .offset(x: f.drift, y: f.up ? -size * 1.1 : 0)
                        .opacity(f.up ? 0 : 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(label)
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

/// Shrinks slightly while pressed.
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
