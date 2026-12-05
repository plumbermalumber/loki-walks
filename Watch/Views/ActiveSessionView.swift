import SwiftUI

/// The live walk, all on one screen and sized to fill it: who and what on top,
/// a big timer, big distance and the weather (or heart rate), then three big round buttons: pee, poop, end.
struct ActiveSessionView: View {
    @Environment(WatchModel.self) private var model
    @State private var ending = false
    @State private var showingDogs = false
    @AppStorage(WalkWeather.heartKey) private var showHeart = false
    private var weather: WalkWeather { WalkWeather.shared }

    var body: some View {
        let kind = model.workout.kind ?? .walk

        GeometryReader { geo in
            let h = geo.size.height
            let gap: CGFloat = 8
            let button = min((geo.size.width - gap * 2) / 3, h * 0.3)

            // Only the numbers redraw each second. The buttons stay put, so Double Tap always finds the Pee button.
            VStack(spacing: 0) {
                // Tap who's walking to uncheck a dog who stayed home, or turn the wrist flick on or off.
                Button { showingDogs = true } label: {
                    HStack(spacing: 3) {
                        Text("\(kind.title) · \(model.dogLabel)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        if model.snapshot.dogs.count > 1 {
                            Image(systemName: "chevron.down")
                                .font(.system(size: h * 0.055, weight: .bold))
                                .opacity(0.7)
                        }
                    }
                    .font(.system(size: h * 0.105, weight: .heavy, design: .rounded))
                    .foregroundStyle(kind.color)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(kind.title) with \(model.dogLabel). Change who's walking")

                TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(spacing: 0) {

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
                        // Shown from the first second, with "--" until the sensor or the weather
                        // answers, so nothing pops in a few seconds after you start.
                        if !showHeart {
                            let temp = weather.temperatureText(metric: model.metric)
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Image(systemName: weather.symbol ?? "cloud.sun.fill")
                                    .font(.system(size: h * 0.075))
                                    .symbolRenderingMode(.multicolor)
                                    .opacity(temp == nil ? 0.4 : 1)
                                Text(temp ?? "--°")
                                    .font(.system(size: h * 0.1, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(temp == nil ? Color.secondary : Color.primary)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(temp.map { "\(weather.conditionName ?? "Weather"), \($0)" } ?? "Weather loading")
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: 2) {
                                Image(systemName: "heart.fill")
                                    .font(.system(size: h * 0.06))
                                    .foregroundStyle(Color.lokiCoral)
                                    .symbolEffect(.pulse)
                                Text(model.workout.heartRate > 0 ? "\(Int(model.workout.heartRate))" : "--")
                                    .font(.system(size: h * 0.1, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Heart rate \(Int(model.workout.heartRate))")
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                }

                    Spacer(minLength: 4)

                    HStack(spacing: gap) {
                        // Double Tap (pinch twice, Apple Watch Series 9 and Ultra 2 or later) logs a pee.
                        RoundIconButton(symbol: "drop.fill", tint: .lokiLilac, label: "Log a pee", size: button,
                                        floater: "drop.fill", doubleTap: true) {
                            model.logBathroom(.pee)
                        }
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
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.workout.chimeText)
        .background(GlowBackground(colors: [kind.color, .clear, .clear], strength: 1.1))
        .sheet(isPresented: $showingDogs) { DogPickerView() }
    }
}

