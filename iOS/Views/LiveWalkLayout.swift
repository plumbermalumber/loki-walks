import SwiftUI

/// The live screen during a walk, jog or play on the iPhone. One layout for a walk tracked on the
/// iPhone and a walk running on the Apple Watch, so the two always look the same:
/// who's out, the big timer inside a ring that fills toward today's goal, glass tiles, and
/// Pee, Poop and End in one glass tray.
struct LiveWalkLayout: View {
    let kind: ActivityKind
    let dogs: [Dog]
    /// "LIVE", "PAUSED", "LIVE ON YOUR WATCH"...
    let status: String
    let paused: Bool
    let elapsed: (Date) -> TimeInterval
    let distanceMeters: Double
    let pees: Int
    let poops: Int
    let metric: Bool
    var fallbackName = ""
    var note: String?
    var toast: String?
    var endLabel = "End"
    var endSymbol = "stop.fill"
    var endTint: Color = .lokiCoral
    /// The round button at the top right: pause on the iPhone, a watch icon for a watch walk.
    var corner: AnyView?
    /// Shown in place of the ring and tiles (the watch didn't answer).
    var replacement: AnyView?
    let onPee: () -> Void
    let onPoop: () -> Void
    let onEnd: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Pee and Poop use the theme color, the same as on the watch.
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue
    private var accent: Color { (AppTheme(rawValue: themeRaw) ?? .loki).accent }
    @AppStorage(LocalAI.enabledKey) private var aiEnabled = false
    @AppStorage(WalkWeather.aiKey) private var weatherAI = true
    /// The optional AI heads up about the next hour.
    @State private var aiTake: String?
    @State private var pulse = false
    @State private var baseMinutes = 0

    private var lead: Dog? { dogs.first }

    var body: some View {
        ZStack {
            GlowBackground(colors: [kind.color, kind.color.opacity(0.4), .lokiLilac.opacity(0.5)], strength: 1.2)
            // Only the ring and the numbers redraw each second. The header and buttons stay put.
            VStack(spacing: 16) {
                header
                weatherCard
                if let replacement {
                    Spacer(minLength: 0)
                    replacement
                    Spacer(minLength: 0)
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let seconds = elapsed(context.date)
                        VStack(spacing: 16) {
                            timerRing(seconds)
                                .frame(maxHeight: .infinity)
                            stats(seconds)
                        }
                    }
                }
                if let note {
                    Text(note)
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                buttons
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) {
                if let toast {
                    ToastLabel(text: toast)
                        .padding(.bottom, 130)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: toast)
        .onAppear {
            pulse = true
            baseMinutes = Self.todayMinutes(for: lead)
        }
        .onChange(of: lead?.id) { _, _ in baseMinutes = Self.todayMinutes(for: lead) }
    }

    /// Who's out and what's happening, with a live dot.
    private var header: some View {
        HStack(spacing: 12) {
            HStack(spacing: -12) {
                ForEach(dogs.prefix(3)) { dog in
                    DogAvatar(dog: dog, size: 46)
                        .overlay(Circle().strokeBorder(Color.black.opacity(0.6), lineWidth: 2))
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle().fill(paused ? Color.lokiButter : Color.lokiCoral)
                        .frame(width: 8, height: 8)
                        .opacity(pulse || paused ? 1 : 0.3)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(), value: pulse)
                    Text(status)
                        .font(.caption.weight(.heavy)).tracking(1.5)
                        .foregroundStyle(paused ? Color.lokiButter : Color.lokiCoral)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Text(title)
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            if let corner { corner }
        }
    }

    /// The weather now and over the next hour, from Apple Weather, so you know what's coming.
    /// "--°" until it answers. With AI on, one labeled line puts the next hour in plain words.
    private var weatherCard: some View {
        let weather = WalkWeather.shared
        let temp = weather.temperatureText(metric: metric)
        let later = weather.laterText(metric: metric)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: weather.symbol ?? "cloud.sun.fill")
                    .font(.system(size: 30))
                    .symbolRenderingMode(.multicolor)
                    .frame(width: 38)
                VStack(alignment: .leading, spacing: 0) {
                    Text(temp ?? "--°")
                        .font(.title2.weight(.heavy)).monospacedDigit()
                        .foregroundStyle(temp == nil ? Color.secondary : Color.primary)
                    Text(weather.conditionName ?? "Checking the sky…")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                if let later {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("IN AN HOUR").font(.caption2.weight(.heavy)).tracking(1).foregroundStyle(.secondary)
                        HStack(spacing: 5) {
                            Image(systemName: weather.laterSymbol ?? "cloud.fill").symbolRenderingMode(.multicolor)
                            Text(later).font(.headline.weight(.heavy)).monospacedDigit()
                        }
                    }
                }
            }
            if let rain = weather.rainOutlook {
                let dry = rain.hasPrefix("No") || rain.hasPrefix("Dry")
                Label(rain, systemImage: dry ? "sun.max.fill" : "cloud.rain.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(dry ? Color.lokiButter : Color.lokiSky)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            if let aiTake, aiEnabled, weatherAI {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "sparkles").font(.caption.weight(.bold)).foregroundStyle(Color.lokiLilac)
                    Text(aiTake).font(.caption.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Text("AI").font(.caption2.weight(.heavy)).foregroundStyle(Color.lokiLilac)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.lokiLilac.opacity(0.18), in: Capsule())
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("AI guess: \(aiTake)")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
        // A new forecast: a new AI line (only with AI on). It only rewords Apple Weather's numbers.
        .task(id: weather.forecastAt) {
            guard aiEnabled, weatherAI, LocalAI.isAvailable,
                  let facts = weather.forecastFacts(metric: metric) else { return }
            aiTake = try? await LocalAI.weatherTake(facts: facts, activity: kind.title.lowercased())
        }
    }

    private var title: String {
        if !dogs.isEmpty { return "\(kind.title) with \(DogNames.label(dogs.map(\.name)))" }
        return fallbackName.isEmpty ? kind.title : "\(kind.title) with \(fallbackName)"
    }

    private let ringRadius: CGFloat = 130

    /// The big timer inside a ring that fills toward today's goal.
    private func timerRing(_ elapsed: TimeInterval) -> some View {
        let goal = lead?.goalMinutes ?? 60
        let total = baseMinutes + Int(elapsed / 60)
        let progress = min(1, Double(baseMinutes) / Double(max(1, goal)) + elapsed / 60 / Double(max(1, goal)))
        return ZStack {
            // A soft breathing halo while moving.
            Circle()
                .fill(kind.color.opacity(0.18))
                .blur(radius: 30)
                .scaleEffect(pulse && !paused ? 1.06 : 0.94)
                .animation(reduceMotion ? nil : .easeInOut(duration: 2.2).repeatForever(), value: pulse)
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 18)
            Circle()
                .trim(from: 0, to: max(0.004, progress))
                .stroke(AngularGradient(colors: [kind.color.opacity(0.6), kind.color, .lokiButter], center: .center),
                        style: StrokeStyle(lineWidth: 18, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.8), value: progress)
            // A little paw rides the tip of the ring.
            Image(systemName: progress >= 1 ? "star.fill" : "pawprint.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.black.opacity(0.75))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.lokiButter))
                .offset(y: -1 * ringRadius)
                .rotationEffect(.degrees(360 * max(0.004, progress)))
                .animation(.easeOut(duration: 0.8), value: progress)
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Image(systemName: kind.symbol)
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(kind.color)
                    .symbolEffect(.pulse, isActive: !paused && !reduceMotion)
                Text(Format.clock(elapsed))
                    .font(.system(size: 62, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.lokiButter)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: Int(elapsed))
                    .opacity(paused ? 0.5 : 1)
                Text(progress >= 1 ? "Goal done today" : "\(total) of \(goal) min today")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 30)
        }
        .frame(width: ringRadius * 2, height: ringRadius * 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Format.clock(elapsed)) so far. \(total) of \(goal) minutes today\(lead.map { " for \($0.name)" } ?? "").")
    }

    /// One glass bar, like the numbers under the timer on the watch: distance (and pace on a
    /// jog), then pees and poops so far.
    private func stats(_ elapsed: TimeInterval) -> some View {
        HStack(spacing: 0) {
            if kind.tracksDistance {
                stat(Format.distanceValue(distanceMeters, metric: metric),
                     Format.distanceUnit(metric: metric).uppercased(),
                     symbol: "point.topleft.down.to.point.bottomright.curvepath.fill", tint: kind.color)
                if kind == .jog {
                    divider
                    stat(pace(elapsed), metric ? "MIN/KM" : "MIN/MI", symbol: "speedometer", tint: kind.color)
                }
                divider
            }
            stat("\(pees)", pees == 1 ? "PEE" : "PEES", symbol: "drop.fill", tint: .lokiLilac)
            divider
            stat("\(poops)", poops == 1 ? "POOP" : "POOPS", symbol: nil, tint: .lokiLilac)
        }
        .padding(.vertical, 14)
        .glassCard(radius: 26)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(width: 1, height: 46)
            .accessibilityHidden(true)
    }

    private func stat(_ value: String, _ label: String, symbol: String?, tint: Color) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                Group {
                    if let symbol { Image(systemName: symbol).font(.footnote.weight(.bold)) }
                    else { PoopShape().fill(tint).frame(width: 14, height: 12) }
                }
                .foregroundStyle(tint)
                Text(label).font(.caption2.weight(.bold)).tracking(0.8).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            Text(value)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(.snappy, value: value)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// Minutes per mile (or km). "--" until there's enough distance, and when it's so slow it
    /// means nothing (standing around, a store).
    private func pace(_ elapsed: TimeInterval) -> String {
        let units = distanceMeters / (metric ? 1000 : 1609.344)
        guard units > 0.05 else { return "--" }
        let perUnit = elapsed / units
        guard perUnit < 30 * 60 else { return "--" }
        return String(format: "%d:%02d", Int(perUnit) / 60, Int(perUnit) % 60)
    }

    /// Pee, poop and end, in one glass tray.
    private var buttons: some View {
        HStack(spacing: 24) {
            RoundIconButton(symbol: "drop.fill", tint: accent, label: "Log a pee", size: 76, floater: "drop.fill", action: onPee)
            RoundIconButton(symbol: "circle", tint: accent, label: "Log a poop", size: 76, poop: true, floater: "poop", action: onPoop)
            RoundIconButton(symbol: endSymbol, tint: endTint, label: endLabel, size: 76, action: onEnd)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard(radius: 32)
    }

    /// Minutes the lead dog already had today, before this walk.
    static func todayMinutes(for dog: Dog?) -> Int {
        guard let dog else { return 0 }
        return RewardEngine.minutes(on: .now, in: DataController.shared.records().filter { $0.dogIDs.contains(dog.id) })
    }

    /// The round glass button at the top right of the header.
    static func corner(_ symbol: String, tint: Color, label: String, action: (() -> Void)? = nil) -> AnyView {
        let icon = Image(systemName: symbol)
            .font(.title3.weight(.bold))
            .foregroundStyle(tint)
            .frame(width: 48, height: 48)
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().strokeBorder(tint.opacity(0.4)))
        if let action {
            return AnyView(Button(action: action) { icon }.buttonStyle(.plain).accessibilityLabel(label))
        }
        return AnyView(icon.accessibilityHidden(true))
    }
}
