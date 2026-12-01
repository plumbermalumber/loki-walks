import SwiftUI

/// A round, icon-only button. On tap, the icon bounces and a soft ring ripples out.
struct RoundIconButton: View {
    let symbol: String
    let tint: Color
    let label: String
    var size: CGFloat = 44
    var action: () -> Void

    @State private var taps = 0
    @State private var ripple = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            taps += 1
            if !reduceMotion {
                ripple = false
                withAnimation(.easeOut(duration: 0.6)) { ripple = true }
            }
            action()
        } label: {
            ZStack {
                Circle()
                    .stroke(tint.opacity(ripple ? 0 : 0.6), lineWidth: 2)
                    .scaleEffect(ripple ? 1.35 : 1)
                Image(systemName: symbol)
                    .font(.system(size: size * 0.38, weight: .bold))
                    .foregroundStyle(tint)
                    .symbolEffect(.bounce, value: taps)
                    .frame(width: size, height: size)
                    .background(tint.opacity(0.18), in: Circle())
                    .overlay(Circle().strokeBorder(tint.opacity(0.4)))
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(label)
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
