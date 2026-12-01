import SwiftUI

struct ActiveSessionView: View {
    @Environment(WatchModel.self) private var model
    @State private var ending = false

    var body: some View {
        let kind = model.workout.kind ?? .walk
        let paused = model.workout.isPaused

        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: 4) {
                Text(paused ? "Paused · sniff break" : "\(kind.title) · \(model.dogLabel)")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(kind.color)
                Text(Format.clock(model.workout.elapsed))
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.lokiButter.opacity(paused ? 0.5 : 1))
                if kind.tracksDistance {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Format.distanceValue(model.workout.distanceMeters, metric: model.metric))
                            .font(.title2.weight(.bold)).monospacedDigit()
                        Text(Format.distanceUnit(metric: model.metric).uppercased())
                            .font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 4)
                HStack(spacing: 8) {
                    Button(paused ? "Resume" : "Pause") { model.workout.togglePause() }
                        .buttonStyle(TintedButtonStyle(tint: .lokiButter))
                    Button("End") {
                        ending = true
                        Task { await model.finish(); ending = false }
                    }
                    .buttonStyle(TintedButtonStyle(tint: .lokiCoral))
                    .disabled(ending)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
        }
        .background(GlowBackground(colors: [kind.color, .clear, .clear], strength: paused ? 0.4 : 1.1)
            .animation(.easeInOut(duration: 0.6), value: paused))
    }
}
