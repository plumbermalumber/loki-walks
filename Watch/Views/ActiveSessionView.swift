import SwiftUI

/// The live walk, all on one screen: time and distance on top,
/// then three big round buttons: pee, poop and end.
struct ActiveSessionView: View {
    @Environment(WatchModel.self) private var model
    @State private var ending = false

    var body: some View {
        let kind = model.workout.kind ?? .walk

        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(spacing: 4) {
                Text("\(kind.title) · \(model.dogLabel)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(kind.color)
                    .lineLimit(1)
                Text(Format.clock(model.workout.elapsed))
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.lokiButter)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: Int(model.workout.elapsed))
                if kind.tracksDistance {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(Format.distanceValue(model.workout.distanceMeters, metric: model.metric))
                            .font(.headline).monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(.snappy, value: Int(model.workout.distanceMeters / 10))
                        Text(Format.distanceUnit(metric: model.metric).uppercased())
                            .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 4)
                GeometryReader { geo in
                    // Three equal circles that use the full width.
                    let gap: CGFloat = 8
                    let size = min((geo.size.width - gap * 2) / 3, geo.size.height, 62)
                    HStack(spacing: gap) {
                        RoundIconButton(symbol: "drop.fill", tint: .lokiLilac, label: "Log a pee", size: size) {
                            model.logBathroom(.pee)
                        }
                        RoundIconButton(symbol: "leaf.fill", tint: .lokiLilac, label: "Log a poop", size: size) {
                            model.logBathroom(.poop)
                        }
                        RoundIconButton(symbol: "stop.fill", tint: .lokiCoral, label: "End", size: size) {
                            ending = true
                            Task { await model.finish(); ending = false }
                        }
                        .disabled(ending)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(height: 62)
            }
            .padding(.horizontal, 2)
        }
        .background(GlowBackground(colors: [kind.color, .clear, .clear], strength: 1.1))
    }
}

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
