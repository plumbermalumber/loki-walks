import SwiftUI
import WatchKit
import WatchConnectivity

/// One screen per thing to do. Turn the Digital Crown to move between them.
/// The order is set on the iPhone (Settings, Apple Watch screens). Pee & Poop is last unless moved.
/// Every page uses the theme's one accent color, so scrolling never changes the colors.
struct CarouselView: View {
    @Environment(WatchModel.self) private var model
    @State private var page: WatchScreen = .walk
    @State private var showingDogs = false
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue

    private var accent: Color { (AppTheme(rawValue: themeRaw) ?? .loki).accent }
    private var screens: [WatchScreen] { WatchScreen.order(model.snapshot.watchOrder) }
    /// The funny line on each page. Picked when LOKI opens, then it holds still.
    @State private var lines: [String: String] = [:]

    var body: some View {
        NavigationStack {
            TabView(selection: $page) {
                ForEach(screens) { screen in
                    Group {
                        switch screen {
                        case .walk: ActivityPage(kind: .walk, line: lines["walk"])
                        case .play: ActivityPage(kind: .play, line: lines["play"])
                        case .jog: ActivityPage(kind: .jog, line: lines["jog"])
                        case .bathroom: ActivityPage(kind: .bathroom, line: lines["bathroom"])
                        case .mood: MoodPage(line: lines["mood"])
                        }
                    }
                    .tag(screen)
                }
            }
            .tabViewStyle(.verticalPage)
            .background(GlowBackground(colors: [accent, accent.opacity(0.5), .clear], strength: 1.1))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showingDogs = true } label: {
                        Text(model.shortDogLabel).font(.footnote.weight(.bold)).lineLimit(1)
                    }
                    .accessibilityLabel("Dogs: \(model.dogLabel). Change")
                }
            }
            .sheet(isPresented: $showingDogs) { DogPickerView() }
        }
        // Always open on the first screen.
        .onAppear {
            page = screens.first ?? .walk
            if lines.isEmpty { shuffleLines() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                page = screens.first ?? .walk
                shuffleLines()
            }
        }
    }

    private func shuffleLines() {
        var picked: [String: String] = [:]
        for key in Taglines.topics.keys {
            picked[key] = Taglines.random(key, extra: model.snapshot.taglines?[key])
        }
        lines = picked
    }
}

/// Every page on the watch, laid out the same way so the text is the same size on each:
/// a big round icon, a title, a line (always room for two), then the page's button.
struct WatchPageLayout<Content: View>: View {
    let symbol: String
    let motion: PageGlyph.Motion
    let title: String
    let tagline: String
    let accent: Color
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Wrist down (always-on screen): everything holds still to save battery.
    @Environment(\.isLuminanceReduced) private var dimmed
    @State private var breathe = false

    var body: some View {
        VStack(spacing: 6) {
            PageGlyph(symbol: symbol, tint: accent, motion: motion)
                .frame(width: 62, height: 62)
                .glassCircle(tint: accent, fallback: .ultraThinMaterial)
                .overlay(Circle().strokeBorder(accent.opacity(breathe ? 0.7 : 0.35)))
                // A slow, gentle "breathing" so the screen feels alive.
                .scaleEffect(breathe ? 1.05 : 1)
                .onAppear { breathing(!dimmed) }
                .onDisappear { breathing(false) }
                .onChange(of: dimmed) { _, down in breathing(!down) }
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 25, weight: .heavy, design: .rounded))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(tagline)
                .font(.system(size: 15.5, weight: .medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            content()
                .padding(.top, 1)
        }
        .padding(.horizontal, 8)
    }

    private func breathing(_ go: Bool) {
        if go, !reduceMotion {
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { breathe = true }
        } else {
            withAnimation(.linear(duration: 0)) { breathe = false }
        }
    }
}

/// Looks like the other pages: a big round icon, a title, a line, and a "Log mood" button.
/// The button opens the emoji ring.
struct MoodPage: View {
    @Environment(WatchModel.self) private var model
    @AppStorage("watch.lastMood") private var lastRaw = ""
    @AppStorage("watch.lastMoodAt") private var lastAt = 0.0
    @State private var showingRing = false
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue
    private var accent: Color { (AppTheme(rawValue: themeRaw) ?? .loki).accent }

    private var last: DogMood? { DogMood(rawValue: lastRaw) }
    private var loggedToday: Bool {
        lastAt > 0 && Calendar.current.isDateInToday(Date(timeIntervalSince1970: lastAt))
    }
    /// The funny line, picked when LOKI opens.
    var line: String?
    private var tagline: String {
        if loggedToday, let last { return "Today: \(last.title.lowercased())" }
        return line ?? "How's the pup feeling?"
    }

    var body: some View {
        WatchPageLayout(symbol: "face.smiling.inverse", motion: .wiggle, title: "Mood", tagline: tagline, accent: accent) {
            if model.snapshot.dogs.isEmpty {
                Text("Add a dog on your iPhone first.")
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
            } else {
                Button("Log mood") { showingRing = true }
                    .buttonStyle(TintedButtonStyle(tint: accent, height: 42))
            }
        }
        .sheet(isPresented: $showingRing) { MoodRingView() }
    }
}

/// All seven moods in a ring of big emoji. Tap one to log it.
struct MoodRingView: View {
    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: DogMood?
    /// The one face that's moving right now, and which flipbook frame it's on.
    @State private var moving: DogMood?
    @State private var frame = 0

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let orb = max(34, size * 0.29)
            // An oval that uses the screen's full height, so the faces have room between them.
            let rx = geo.size.width / 2 - orb / 2 - 1
            let ry = max(rx, geo.size.height / 2 - orb / 2 - 2)
            ZStack {
                Ellipse()
                    .strokeBorder((picked?.color ?? .lokiCoral).opacity(0.25), lineWidth: 1)
                    .frame(width: rx * 2, height: ry * 2)
                ForEach(Array(DogMood.allCases.enumerated()), id: \.element) { index, mood in
                    let angle = Angle.degrees(Double(index) / Double(DogMood.allCases.count) * 360 - 90)
                    let alive = moving == mood && picked == nil
                    Button { log(mood) } label: {
                        Text(alive ? mood.frames[frame % mood.frames.count] : mood.emoji)
                            .font(.system(size: orb * 0.82))
                            .rotationEffect(.degrees(alive ? (frame % 2 == 0 ? -8 : 8) : 0))
                            .frame(width: orb, height: orb)
                            .clipShape(Circle())
                            // Each face sits in its own drop of glass, tinted with the mood's color.
                            .glassCircle(tint: mood.color,
                                         fallback: mood.color.opacity(picked == mood ? 0.9 : (alive ? 0.4 : 0.22)),
                                         strength: picked == mood ? 0.8 : (alive ? 0.45 : 0.25))
                            .scaleEffect(picked == mood ? 1.2 : (alive ? 1.08 : 1))
                            .animation(.spring(response: 0.25, dampingFraction: 0.5), value: frame)
                    }
                    .buttonStyle(.plain)
                    .offset(x: cos(angle.radians) * rx, y: sin(angle.radians) * ry)
                    .accessibilityLabel(mood.title)
                }
                VStack(spacing: 1) {
                    Text(picked?.title ?? "Tap a face")
                        .font(.system(size: size * 0.13, weight: .heavy, design: .rounded))
                        .foregroundStyle(picked?.color ?? .primary)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(model.shortDogLabel)
                        .font(.system(size: size * 0.09, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.5)
                }
                .frame(width: size * 0.48)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            // Sits a touch high, so the ring looks centered on the round-cornered screen.
            .offset(y: -geo.size.height * 0.03)
        }
        .sensoryFeedback(.selection, trigger: picked)
        .task { await liven() }
    }

    /// Every few seconds one face, picked at random, comes alive for a couple of seconds.
    private func liven() async {
        guard !reduceMotion else { return }
        var last: DogMood?
        while !Task.isCancelled, picked == nil {
            try? await Task.sleep(for: .seconds(1.2))
            let next = DogMood.allCases.filter { $0 != last }.randomElement()
            last = next
            moving = next
            for step in 0..<8 {
                guard !Task.isCancelled, picked == nil else { return }
                frame = step
                try? await Task.sleep(for: .seconds(0.28))
            }
            withAnimation(.easeOut(duration: 0.2)) { moving = nil }
            frame = 0
        }
    }

    private func log(_ mood: DogMood) {
        guard picked == nil else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { picked = mood }
        model.logMood(mood)
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            dismiss()
        }
    }
}

/// The icon inside each page's circle, moving a little, and never outside the circle:
/// Walk steps in place, Jog runs in place, Play's ball bounces, a drop falls on Pee & Poop,
/// and Mood's face wiggles. Still with Reduce Motion, and only moving while its page shows.
struct PageGlyph: View {
    enum Motion {
        case walk, jog, bounce, drip, wiggle
        init(_ kind: ActivityKind) {
            switch kind {
            case .walk: self = .walk
            case .jog: self = .jog
            case .play: self = .bounce
            case .bathroom: self = .drip
            }
        }
    }

    let symbol: String
    let tint: Color
    let motion: Motion
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed
    @State private var on = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 30, weight: .semibold))
            .foregroundStyle(tint)
            .rotationEffect(.degrees(tilt))
            .offset(x: shift.width, y: shift.height)
            .opacity(motion == .drip && on ? 0.15 : 1)
            .frame(width: 62, height: 62)
            .clipShape(Circle())
            .onAppear { moving(!dimmed) }
            // Stops the loop when the page scrolls away or the wrist goes down, so it costs nothing then.
            .onDisappear { moving(false) }
            .onChange(of: dimmed) { _, down in moving(!down) }
    }

    private func moving(_ go: Bool) {
        if go, !reduceMotion {
            on = false
            withAnimation(animation) { on = true }
        } else {
            withAnimation(.linear(duration: 0)) { on = false }
        }
    }

    private var tilt: Double {
        switch motion {
        case .walk: return on ? 5 : -5
        case .jog: return on ? 8 : -2
        case .wiggle: return on ? 10 : -10
        default: return 0
        }
    }

    private var shift: CGSize {
        switch motion {
        case .walk: return CGSize(width: 0, height: on ? -2 : 1)
        case .jog: return CGSize(width: 0, height: on ? -5 : 2)
        case .bounce: return CGSize(width: 0, height: on ? 10 : -12)
        case .drip: return CGSize(width: 0, height: on ? 20 : -4)
        case .wiggle: return .zero
        }
    }

    private var animation: Animation {
        switch motion {
        case .walk: return .easeInOut(duration: 0.45).repeatForever(autoreverses: true)
        case .jog: return .easeInOut(duration: 0.24).repeatForever(autoreverses: true)
        case .bounce: return .easeIn(duration: 0.42).repeatForever(autoreverses: true)
        case .drip: return .easeIn(duration: 1.1).repeatForever(autoreverses: false)
        case .wiggle: return .easeInOut(duration: 0.9).repeatForever(autoreverses: true)
        }
    }
}

struct ActivityPage: View {
    let kind: ActivityKind
    @Environment(WatchModel.self) private var model
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue
    private var accent: Color { (AppTheme(rawValue: themeRaw) ?? .loki).accent }
    /// The funny line, picked when LOKI opens.
    var line: String?

    var body: some View {
        WatchPageLayout(symbol: kind.symbol, motion: PageGlyph.Motion(kind), title: kind.title,
                        tagline: line ?? kind.tagline, accent: accent) {
            if model.snapshot.dogs.isEmpty {
                Text("Add a dog on your iPhone first.")
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
            } else if kind == .bathroom {
                HStack(spacing: 8) {
                    ForEach(BathroomType.allCases) { type in
                        Button(type.title) { model.logBathroom(type) }
                            .buttonStyle(TintedButtonStyle(tint: accent, height: 42))
                    }
                }
            } else {
                Button("Start") {
                    Task {
                        // If Health permission was missed, ask now, right when it matters.
                        await model.workout.requestAuthorization()
                        model.start(kind)
                    }
                }
                .buttonStyle(TintedButtonStyle(tint: accent, height: 42))
                .accessibilityLabel("Start \(kind.title)")
            }
        }
    }
}

/// Flick lab: records every fast wrist spin, how hard it was and whether it counted, then sends
/// the recording to the iPhone (Settings, Apple Watch, Flick lab) to share, so the flick can be
/// tuned on real wrists. Two kinds: flicking on purpose, or just walking (to catch false ones).
struct FlickLabView: View {
    @State private var detector = FlickDetector()
    @State private var session: FlickLabSession?
    @State private var mode = "flicks"
    @State private var jogging = false
    @State private var sent = false

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if let session {
                    Text(session.mode == "flicks" ? "Flick twice, rest, repeat" : "Walk normally, no flicks")
                        .font(.footnote.weight(.semibold)).multilineTextAlignment(.center)
                    HStack(spacing: 14) {
                        count("\(session.doubles.count)", "doubles", .lokiMint)
                        count("\(session.spins.count)", "spins", .lokiSky)
                    }
                    if session.mode == "flicks" {
                        Button("Missed it") { mark() }
                            .buttonStyle(TintedButtonStyle(tint: .lokiCoral, height: 40))
                    }
                    Button("Stop and send") { finish() }
                        .buttonStyle(TintedButtonStyle(tint: .lokiMint, height: 40))
                    ForEach(Array(session.spins.suffix(4).reversed().enumerated()), id: \.offset) { _, s in
                        HStack(spacing: 4) {
                            Image(systemName: s.counted ? "checkmark.circle.fill" : "xmark.circle")
                                .foregroundStyle(s.counted ? Color.lokiMint : Color.secondary)
                            Text("spin \(String(format: "%.1f", s.spin)) jolt \(String(format: "%.1f", s.jolt))")
                                .font(.caption2.monospacedDigit())
                            Spacer(minLength: 0)
                        }
                    }
                } else {
                    Text("Flick lab")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                    if sent {
                        Text("Sent to your iPhone: Settings, Apple Watch, Flick lab.")
                            .font(.caption2).foregroundStyle(Color.lokiMint).multilineTextAlignment(.center)
                    }
                    Toggle("Jog settings", isOn: $jogging)
                    Button("Record flicks") { mode = "flicks"; begin() }
                        .buttonStyle(TintedButtonStyle(tint: .lokiMint, height: 40))
                    Button("Record walking") { mode = "walking"; begin() }
                        .buttonStyle(TintedButtonStyle(tint: .lokiSky, height: 40))
                    Text("Flicking: double flick 10 times, tap Missed it when one didn't buzz. Just walking: walk a few minutes without flicking, to catch false ones.")
                        .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 6)
        }
        .onDisappear {
            if session != nil { finish() }
        }
    }

    private func count(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundStyle(tint)
                .contentTransition(.numericText())
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func elapsed() -> Double { Date().timeIntervalSince(session?.start ?? .now) }

    private func begin() {
        sent = false
        session = FlickLabSession(start: .now, mode: mode, jogging: jogging)
        detector.onSpin = { spin, jolt, length, counted in
            guard session != nil else { return }
            session?.spins.append(.init(at: elapsed(), spin: spin, jolt: jolt, length: length, counted: counted))
        }
        detector.start(jogging: jogging) { count in
            guard session != nil else { return }
            if count >= 2 {
                withAnimation { session?.doubles.append(elapsed()) }
                WKInterfaceDevice.current().play(.notification)
            } else {
                WKInterfaceDevice.current().play(.click)
            }
        }
    }

    private func mark() {
        session?.misses.append(elapsed())
        WKInterfaceDevice.current().play(.failure)
    }

    private func finish() {
        detector.stop()
        detector.onSpin = nil
        guard var done = session else { return }
        session = nil
        done.seconds = Date().timeIntervalSince(done.start)
        if let data = try? JSONCoding.encoder.encode(done) {
            WCSession.default.transferUserInfo([SyncKeys.flickLab: data])
            sent = true
        }
    }
}

struct DogPickerView: View {
    @Environment(WatchModel.self) private var model
    @AppStorage("saveToHealth") private var saveToHealth = true
    @AppStorage("flick.enabled") private var flick = false
    @AppStorage(WalkWeather.alertsKey) private var weatherAlerts = true
    @AppStorage(WalkWeather.heartKey) private var showHeart = false
    @AppStorage(LiquidGlass.key) private var liquid = true
    @State private var healthNote = false
    @State private var practicing = false

    var body: some View {
        List {
            Section {
                ForEach(model.snapshot.dogs) { dog in
                    Button {
                        model.toggleDog(dog.id)
                    } label: {
                        HStack {
                            Text(dog.name)
                            Spacer()
                            if model.selectedDogs.contains(where: { $0.id == dog.id }) {
                                Image(systemName: "checkmark").foregroundStyle(Color.lokiMint)
                            }
                        }
                    }
                }
            } header: {
                Text(model.workout.isActive ? "Who's walking?" : "Who's coming?")
            } footer: {
                if model.snapshot.dogs.count > 1 {
                    Text(model.workout.isActive
                         ? "Uncheck a dog who stayed home. The walk counts for whoever is checked when it ends."
                         : "Everyone's checked to start. LOKI remembers who came last time.")
                }
            }
            Section {
                Toggle("Wrist flick (beta)", isOn: $flick)
                    .onChange(of: flick) { _, on in model.flickEnabled = on }
                Button("Flick lab") { practicing = true }
            } footer: {
                Text("During a walk or jog, snap your wrist sharply twice, like shaking down a thermometer, to log a poop. Your arm can be anywhere. A strong double buzz says it's logged. Normal arm swing and a single tug on the leash are ignored. Double Tap (finger and thumb, twice) logs a pee on Series 9, Ultra 2 and newer. That one is Apple's, and only works while the screen is awake.")
            }
            Section {
                Toggle("Rain and storm alerts", isOn: $weatherAlerts)
                Toggle("Heart rate instead", isOn: $showHeart)
            } header: {
                Text("Weather")
            } footer: {
                Text((WalkWeather.shared.problem.map { "Last check: \($0)\n\n" } ?? "") + "During a walk LOKI shows the temperature and taps your wrist if rain or a storm is here or on the way. Your iPhone rings too. Uses the location you already allowed for walks. \u{F8FF} Weather. Data sources: weatherkit.apple.com/legal-attribution.html")
            }
            if LiquidGlass.supported {
                Section {
                    Toggle("Liquid Glass", isOn: $liquid)
                } footer: {
                    Text("Glass buttons and circles. Turn off for solid colors.")
                }
            }
            Section {
                Toggle("Count for me too", isOn: $saveToHealth)
                Button("Apple Health access") {
                    Task {
                        if await model.workout.healthNeedsAsking() {
                            await model.workout.requestAuthorization()
                        } else {
                            healthNote = true
                        }
                    }
                }
            } footer: {
                Text(healthNote
                     ? "Health access is already set. To change it, open the Health app on your iPhone, tap your picture, then Apps, then LOKI."
                     : "Also saves walks to your Apple Health with calories, distance, heart rate and the route, so they count toward your own activity.")
            }
        }
        .sheet(isPresented: $practicing) { FlickLabView() }
    }
}

/// A short message, like "Pee logged. Hydrant secured."
/// Normally a card over a dimmed screen; tap to close it sooner.
/// During a walk it's a small banner at the top that never covers the buttons, so a second
/// Double Tap or tap on Pee still lands while it's showing.
struct ToastView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        let walking = model.workout.isActive
        ZStack(alignment: walking ? .top : .center) {
            if let toast = model.toast {
                if !walking {
                    Color.black.opacity(0.6)
                        .ignoresSafeArea()
                        .transition(.opacity)
                }
                ToastLabel(text: toast, compact: walking)
                    .padding(.horizontal, 6)
                    .transition(walking ? .move(edge: .top).combined(with: .opacity) : .scale(scale: 0.85).combined(with: .opacity))
                    .task(id: toast) {
                        try? await Task.sleep(for: .seconds(2.4))
                        withAnimation { model.toast = nil }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: walking ? .top : .center)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation { model.toast = nil } }
        .allowsHitTesting(model.toast != nil && !walking)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: model.toast)
        .accessibilityAddTraits(.isStaticText)
    }
}
