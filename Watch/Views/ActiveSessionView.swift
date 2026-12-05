import SwiftUI

/// The live walk, all on one screen and sized to fill it: who and what on top,
/// a big timer, big distance and the weather (or heart rate), then three big round buttons: pee, poop, end.
/// On a walk or jog, tap the distance for the way back to where you started.
struct ActiveSessionView: View {
    @Environment(WatchModel.self) private var model
    @State private var ending = false
    @State private var showingDogs = false
    @State private var showingWayBack = false
    @AppStorage(WalkWeather.heartKey) private var showHeart = false
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue
    private var weather: WalkWeather { WalkWeather.shared }
    /// The same one color as the Walk page before and the summary after, so the three feel like one flow.
    private var accent: Color { (AppTheme(rawValue: themeRaw) ?? .loki).accent }

    var body: some View {
        let kind = model.workout.kind ?? .walk

        livePage(kind)
        .overlay(alignment: .top) {
            if let text = model.workout.chimeText {
                ToastLabel(text: text, compact: true)
                    .padding(.horizontal, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.workout.chimeText)
        .background(GlowBackground(colors: [accent, accent.opacity(0.5), .clear], strength: 1.1))
        .sheet(isPresented: $showingDogs) { DogPickerView() }
        .sheet(isPresented: $showingWayBack) { WayHomePage(accent: accent) }
    }

    private func livePage(_ kind: ActivityKind) -> some View {
        GeometryReader { geo in
            let h = geo.size.height
            let gap: CGFloat = 8
            let button = min((geo.size.width - gap * 2) / 3, h * 0.3)

            // Only the numbers redraw each second. The buttons stay put, so Double Tap always finds the Pee button.
            VStack(spacing: 0) {
                // Tap who's walking to uncheck a dog who stayed home, or turn the wrist flick on or off.
                Button { showingDogs = true } label: {
                    HStack(spacing: 3) {
                        Text("\(kind.title) · \(model.shortDogLabel)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        if model.snapshot.dogs.count > 1 {
                            Image(systemName: "chevron.down")
                                .font(.system(size: h * 0.055, weight: .bold))
                                .opacity(0.7)
                        }
                    }
                    .font(.system(size: h * 0.095, weight: .heavy, design: .rounded))
                    .foregroundStyle(accent)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(kind.title) with \(model.dogLabel). Change who's walking")

                TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(spacing: 0) {

                    Text(Format.clock(model.workout.elapsed))
                        .font(.system(size: h * 0.21, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: Int(model.workout.elapsed))

                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        if kind.tracksDistance {
                            // Tap the distance for the way back to where you started.
                            Button { showingWayBack = true } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 3) {
                                    Text(Format.distanceValue(model.workout.distanceMeters, metric: model.metric))
                                        .font(.system(size: h * 0.16, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                        .animation(.snappy, value: Int(model.workout.distanceMeters / 10))
                                    Text(Format.distanceUnit(metric: model.metric).uppercased())
                                        .font(.system(size: h * 0.07, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Image(systemName: "location.north.circle.fill")
                                        .font(.system(size: h * 0.08, weight: .bold))
                                        .foregroundStyle(accent)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                            .accessibilityHint("Shows the way back to where you started")
                        }
                        // Shown from the first second, with "--" until the sensor or the weather
                        // answers, so nothing pops in a few seconds after you start.
                        if !showHeart {
                            let temp = weather.temperatureText(metric: model.metric)
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Image(systemName: weather.symbol ?? "cloud.sun.fill")
                                    .font(.system(size: h * 0.12))
                                    .symbolRenderingMode(.multicolor)
                                Text(temp ?? "--°")
                                    .font(.system(size: h * 0.16, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(temp == nil ? Color.secondary : Color.primary)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(temp.map { "\(weather.conditionName ?? "Weather"), \($0)" } ?? "Weather loading")
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: 2) {
                                Image(systemName: "heart.fill")
                                    .font(.system(size: h * 0.1))
                                    .foregroundStyle(Color.lokiCoral)
                                    .symbolEffect(.pulse)
                                Text(model.workout.heartRate > 0 ? "\(Int(model.workout.heartRate))" : "--")
                                    .font(.system(size: h * 0.16, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Heart rate \(Int(model.workout.heartRate))")
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                }
                }

                    Spacer(minLength: 4)

                    HStack(spacing: gap) {
                        // Double Tap (pinch twice, Apple Watch Series 9 and Ultra 2 or later) logs a pee.
                        RoundIconButton(symbol: "drop.fill", tint: accent, label: "Log a pee", size: button,
                                        floater: "drop.fill", doubleTap: true, pulse: model.peePulse) {
                            model.logBathroom(.pee)
                        }
                        RoundIconButton(symbol: "circle", tint: accent, label: "Log a poop", size: button,
                                        poop: true, floater: "poop", pulse: model.poopPulse) {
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
}

/// The second screen during a walk or jog: an arrow pointing back to where you started, and how far
/// that is in a straight line. Uses the watch's compass when it has one, else your direction of travel.
/// Everything stays on the watch.
struct WayHomePage: View {
    let accent: Color
    @Environment(WatchModel.self) private var model

    var body: some View {
        let workout = model.workout
        VStack(spacing: 6) {
            Text("Way back")
                .font(.system(.headline, design: .rounded).weight(.heavy))
                .foregroundStyle(accent)
            if let home = workout.home, let here = workout.here {
                let away = here.distance(from: home)
                if away < 30 {
                    Image(systemName: "house.fill")
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(accent)
                        .frame(width: 92, height: 92)
                        .glassCircle(tint: accent, fallback: .ultraThinMaterial)
                    Text("You're back where you started")
                        .font(.footnote).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else {
                    let bearing = WorkoutManager.bearing(from: here.coordinate, to: home.coordinate)
                    let facing = workout.facing
                    Image(systemName: "location.north.fill")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(accent)
                        .rotationEffect(.degrees(bearing - (facing ?? 0)))
                        .animation(.easeOut(duration: 0.4), value: Int(bearing - (facing ?? 0)))
                        .frame(width: 92, height: 92)
                        .glassCircle(tint: accent, fallback: .ultraThinMaterial)
                        .overlay(alignment: .top) {
                            // No compass or direction yet: the arrow is drawn with north up.
                            if facing == nil {
                                Text("N").font(.caption2.weight(.heavy)).foregroundStyle(.secondary).offset(y: -12)
                            }
                        }
                        .accessibilityHidden(true)
                    Text(Format.distance(away, metric: model.metric))
                        .font(.system(.title3, design: .rounded).weight(.heavy))
                        .monospacedDigit()
                    Text(facing == nil ? "Straight line home. North is up." : "Straight line to where you started")
                        .font(.caption2).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2).minimumScaleFactor(0.8)
                }
            } else {
                ProgressView()
                Text("Finding where you started…")
                    .font(.footnote).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .onAppear { model.workout.startCompass() }
        .onDisappear { model.workout.stopCompass() }
    }
}

