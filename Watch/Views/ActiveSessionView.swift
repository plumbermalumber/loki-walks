import SwiftUI

/// The live walk, all on one screen and sized to fill it: who and what on top,
/// a big timer, big distance and heart rate, then three big round buttons: pee, poop, end.
struct ActiveSessionView: View {
    @Environment(WatchModel.self) private var model
    @State private var ending = false

    var body: some View {
        let kind = model.workout.kind ?? .walk

        GeometryReader { geo in
            let h = geo.size.height
            let gap: CGFloat = 8
            let button = min((geo.size.width - gap * 2) / 3, h * 0.3)

            TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(spacing: 0) {
                    Text("\(kind.title) · \(model.dogLabel)")
                        .font(.system(size: h * 0.075, weight: .bold))
                        .foregroundStyle(kind.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)

                    Text(Format.clock(model.workout.elapsed))
                        .font(.system(size: h * 0.25, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.lokiButter)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: Int(model.workout.elapsed))

                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        if kind.tracksDistance {
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Text(Format.distanceValue(model.workout.distanceMeters, metric: model.metric))
                                    .font(.system(size: h * 0.13, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                    .animation(.snappy, value: Int(model.workout.distanceMeters / 10))
                                Text(Format.distanceUnit(metric: model.metric).uppercased())
                                    .font(.system(size: h * 0.06, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        if model.workout.heartRate > 0 {
                            HStack(alignment: .firstTextBaseline, spacing: 2) {
                                Image(systemName: "heart.fill")
                                    .font(.system(size: h * 0.06))
                                    .foregroundStyle(Color.lokiCoral)
                                    .symbolEffect(.pulse)
                                Text("\(Int(model.workout.heartRate))")
                                    .font(.system(size: h * 0.1, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Heart rate \(Int(model.workout.heartRate))")
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                    Spacer(minLength: 4)

                    HStack(spacing: gap) {
                        RoundIconButton(symbol: "drop.fill", tint: .lokiLilac, label: "Log a pee", size: button,
                                        floater: "drop.fill") {
                            model.logBathroom(.pee)
                        }
                        // Double Tap (pinch twice, Apple Watch Series 9 and Ultra 2 or later) logs a pee.
                        .doubleTapShortcut()
                        RoundIconButton(symbol: "circle", tint: .lokiLilac, label: "Log a poop", size: button,
                                        poop: true, floater: "poop") {
                            model.logBathroom(.poop)
                        }
                        RoundIconButton(symbol: "stop.fill", tint: .lokiCoral, label: "End", size: button) {
                            ending = true
                            Task { await model.finish(); ending = false }
                        }
                        .disabled(ending)
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .overlay(alignment: .top) {
            if let text = model.workout.chimeText {
                Label(text, systemImage: "bell.fill")
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .padding(10)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .overlay {
            if let type = model.pendingFlick {
                FlickConfirmView(type: type)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.workout.chimeText)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: model.pendingFlick)
        .background(GlowBackground(colors: [kind.color, .clear, .clear], strength: 1.1))
    }
}

/// "Pee in 3…" after a wrist flick, with Undo. Logs by itself when the ring runs out.
struct FlickConfirmView: View {
    let type: BathroomType
    @Environment(WatchModel.self) private var model
    @State private var drain = false

    var body: some View {
        GeometryReader { geo in
            // The countdown runs around the screen's own rounded edge, corners included.
            let edge = RoundedRectangle(cornerRadius: max(8, ScreenShape.cornerRadius(for: geo.size) - 3), style: .continuous)
            ZStack {
                edge.fill(Color(white: 0.08))
                edge.inset(by: 3).stroke(Color.lokiLilac.opacity(0.2), lineWidth: 6)
                edge.inset(by: 3)
                    .trim(from: 0, to: drain ? 0 : 1)
                    .stroke(Color.lokiLilac, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                VStack(spacing: 8) {
                    Group {
                        if type == .poop {
                            PoopShape().fill(Color.lokiLilac).frame(width: 30, height: 28)
                        } else {
                            Image(systemName: "drop.fill").font(.system(size: 30)).foregroundStyle(Color.lokiLilac)
                        }
                    }
                    .frame(width: 60, height: 60)
                    .background(Color.lokiLilac.opacity(0.18), in: Circle())
                    Text(type == .poop ? "Poop?" : "Pee?")
                        .font(.title3.weight(.heavy))
                    HStack(spacing: 8) {
                        Button("Undo") { model.cancelFlick() }
                            .buttonStyle(TintedButtonStyle(tint: .lokiCoral))
                        Button("Log") { model.confirmFlick() }
                            .buttonStyle(TintedButtonStyle(tint: .lokiMint))
                    }
                    Text("Logs by itself in 3 seconds")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
            }
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(.linear(duration: 3)) { drain = true } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(type == .poop ? "Wrist flick: log a poop?" : "Wrist flick: log a pee?")
    }
}

extension View {
    /// Double Tap on newer watches, when the watch supports it. Nothing on older ones.
    @ViewBuilder
    func doubleTapShortcut() -> some View {
        if #available(watchOS 11.0, *) {
            self.handGestureShortcut(.primaryAction)
        } else {
            self
        }
    }
}
