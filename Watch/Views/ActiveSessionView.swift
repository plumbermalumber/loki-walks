import SwiftUI

/// The live walk. Page 1: time, distance, pause and end.
/// Turn the crown (or swipe up) for page 2: log a pee or poop without stopping the walk.
struct ActiveSessionView: View {
    @Environment(WatchModel.self) private var model
    @State private var page = 0

    var body: some View {
        let kind = model.workout.kind ?? .walk
        let paused = model.workout.isPaused

        TabView(selection: $page) {
            MetricsPage(kind: kind, paused: paused, showBathroom: { withAnimation { page = 1 } })
                .tag(0)
            BathroomPage(done: { withAnimation { page = 0 } })
                .tag(1)
        }
        .tabViewStyle(.verticalPage)
        .background(GlowBackground(colors: [kind.color, .clear, .clear], strength: paused ? 0.4 : 1.1)
            .animation(.easeInOut(duration: 0.6), value: paused))
    }
}

private struct MetricsPage: View {
    let kind: ActivityKind
    let paused: Bool
    var showBathroom: () -> Void

    @Environment(WatchModel.self) private var model
    @State private var ending = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(paused ? "Paused · sniff break" : "\(kind.title) · \(model.dogLabel)")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(kind.color)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button(action: showBathroom) {
                        Image(systemName: "drop.fill")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Color.lokiLilac)
                            .frame(width: 32, height: 32)
                            .background(Color.lokiLilac.opacity(0.18), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Log a pee or poop")
                }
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
    }
}

private struct BathroomPage: View {
    var done: () -> Void
    @Environment(WatchModel.self) private var model

    var body: some View {
        VStack(spacing: 8) {
            Text("Mid-walk business")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.lokiLilac)
            ForEach(BathroomType.allCases) { type in
                Button {
                    model.logBathroom(type)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: done)
                } label: {
                    Label(type.title, systemImage: type == .pee ? "drop.fill" : "leaf.fill")
                }
                .buttonStyle(TintedButtonStyle(tint: .lokiLilac))
            }
            Text("The walk keeps running.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 6)
    }
}
