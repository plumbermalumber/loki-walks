import SwiftUI

/// The live walk, all on one screen:
/// time and distance, then round icon buttons for pee and poop,
/// then recall, pause and end.
struct ActiveSessionView: View {
    @Environment(WatchModel.self) private var model
    @State private var ending = false

    var body: some View {
        let kind = model.workout.kind ?? .walk
        let paused = model.workout.isPaused

        ZStack {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(spacing: 6) {
                    Text(paused ? "Paused · sniff break" : "\(kind.title) · \(model.dogLabel)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(kind.color)
                        .lineLimit(1)
                    Text(Format.clock(model.workout.elapsed))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.lokiButter.opacity(paused ? 0.5 : 1))
                    if kind.tracksDistance {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(Format.distanceValue(model.workout.distanceMeters, metric: model.metric))
                                .font(.headline).monospacedDigit()
                            Text(Format.distanceUnit(metric: model.metric).uppercased())
                                .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Spacer(minLength: 2)
                    HStack(spacing: 8) {
                        RoundIconButton(symbol: "drop.fill", tint: .lokiLilac, label: "Log a pee") { model.logBathroom(.pee) }
                        RoundIconButton(symbol: "leaf.fill", tint: .lokiLilac, label: "Log a poop") { model.logBathroom(.poop) }
                    }
                    HStack(spacing: 8) {
                        RoundIconButton(symbol: "speaker.wave.2.fill", tint: .lokiSky, label: "Recall sound") {
                            RecallSound.shared.play()
                        }
                        RoundIconButton(symbol: paused ? "play.fill" : "pause.fill", tint: .lokiButter,
                                        label: paused ? "Resume" : "Pause") { model.workout.togglePause() }
                        RoundIconButton(symbol: "stop.fill", tint: .lokiCoral, label: "End") {
                            ending = true
                            Task { await model.finish(); ending = false }
                        }
                        .disabled(ending)
                    }
                }
                .padding(.horizontal, 4)
            }
        }
        .background(GlowBackground(colors: [kind.color, .clear, .clear], strength: paused ? 0.4 : 1.1)
            .animation(.easeInOut(duration: 0.6), value: paused))
    }
}

/// A round, icon-only button.
struct RoundIconButton: View {
    let symbol: String
    let tint: Color
    let label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.18), in: Circle())
                .overlay(Circle().strokeBorder(tint.opacity(0.4)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
