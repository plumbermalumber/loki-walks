import SwiftUI

/// One screen per thing to do. Turn the Digital Crown to move between them. Mood is last.
enum WatchPage: Hashable {
    case activity(ActivityKind)
    case mood

    var color: Color {
        switch self {
        case .activity(let kind): return kind.color
        case .mood: return .lokiCoral
        }
    }
}

struct CarouselView: View {
    @Environment(WatchModel.self) private var model
    @State private var page: WatchPage = .activity(.walk)
    @State private var showingDogs = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            TabView(selection: $page) {
                // Order: Walk, Play, Jog, Pee & Poop, Mood.
                ForEach([ActivityKind.walk, .play, .jog, .bathroom]) { kind in
                    ActivityPage(kind: kind)
                        .tag(WatchPage.activity(kind))
                }
                MoodPage()
                    .tag(WatchPage.mood)
            }
            .tabViewStyle(.verticalPage)
            .background(GlowBackground(colors: [page.color, page.color.opacity(0.5), .clear], strength: 1.1)
                .animation(.easeInOut(duration: 0.6), value: page))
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
        // Always open on Walk, the first screen.
        .onAppear { page = .activity(.walk) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { page = .activity(.walk) }
        }
    }
}

/// Looks like the other pages: a big round icon, a title, a line, and a "Log mood" button.
/// The button opens the emoji ring.
struct MoodPage: View {
    @Environment(WatchModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("watch.lastMood") private var lastRaw = ""
    @AppStorage("watch.lastMoodAt") private var lastAt = 0.0
    @State private var breathe = false
    @State private var showingRing = false

    private var last: DogMood? { DogMood(rawValue: lastRaw) }
    private var loggedToday: Bool {
        lastAt > 0 && Calendar.current.isDateInToday(Date(timeIntervalSince1970: lastAt))
    }
    private var tagline: String {
        if loggedToday, let last { return "Today: \(last.title.lowercased())" }
        return "How's the pup feeling?"
    }

    var body: some View {
        VStack(spacing: 6) {
            PageGlyph(symbol: "face.smiling.inverse", tint: .lokiCoral, motion: .wiggle)
                .frame(width: 62, height: 62)
                .glassCircle(tint: .lokiCoral, fallback: .ultraThinMaterial)
                .overlay(Circle().strokeBorder(Color.lokiCoral.opacity(breathe ? 0.7 : 0.35)))
                .scaleEffect(breathe ? 1.05 : 1)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { breathe = true }
                }
                .accessibilityHidden(true)
            Text("Mood")
                .font(.title2.weight(.heavy))
                .foregroundStyle(Color.lokiCoral)
            Text(tagline)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if model.snapshot.dogs.isEmpty {
                Text("Add a dog on your iPhone first.")
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            } else {
                Button("Log mood") { showingRing = true }
                    .buttonStyle(TintedButtonStyle(tint: .lokiCoral))
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 8)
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
                VStack(spacing: 0) {
                    Text(picked?.title ?? "Tap a face")
                        .font(.system(size: size * 0.09, weight: .heavy, design: .rounded))
                        .foregroundStyle(picked?.color ?? .secondary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(model.shortDogLabel)
                        .font(.system(size: size * 0.065, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(width: size * 0.4)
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
            .onAppear {
                guard !reduceMotion else { return }
                on = false
                withAnimation(animation) { on = true }
            }
            .onDisappear {
                // Stops the loop when the page scrolls away, so it costs nothing off screen.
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        VStack(spacing: 6) {
            PageGlyph(symbol: kind.symbol, tint: kind.color, motion: PageGlyph.Motion(kind))
                .frame(width: 62, height: 62)
                .glassCircle(tint: kind.color, fallback: .ultraThinMaterial)
                .overlay(Circle().strokeBorder(kind.color.opacity(breathe ? 0.7 : 0.35)))
                // A slow, gentle "breathing" so the screen feels alive.
                .scaleEffect(breathe ? 1.05 : 1)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { breathe = true }
                }
                .accessibilityHidden(true)
            Text(kind.title)
                .font(.title2.weight(.heavy))
                .foregroundStyle(kind.color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(kind.tagline)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if model.snapshot.dogs.isEmpty {
                Text("Add a dog on your iPhone first.")
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            } else if kind == .bathroom {
                HStack(spacing: 8) {
                    ForEach(BathroomType.allCases) { type in
                        Button(type.title) { model.logBathroom(type) }
                            .buttonStyle(TintedButtonStyle(tint: kind.color))
                    }
                }
                .padding(.top, 4)
            } else {
                Button("Start") {
                    Task {
                        // If Health permission was missed, ask now, right when it matters.
                        await model.workout.requestAuthorization()
                        model.start(kind)
                    }
                }
                    .buttonStyle(TintedButtonStyle(tint: kind.color))
                    .padding(.top, 4)
                    .accessibilityLabel("Start \(kind.title)")
            }
        }
        .padding(.horizontal, 8)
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
            } footer: {
                Text("During a walk or jog, flick your wrist twice quickly to log a poop. Double Tap (tap your finger and thumb together twice) logs a pee on Apple Watch Series 9, Ultra 2 and newer. A single flick does nothing, so normal arm swing is ignored.")
            }
            Section {
                Toggle("Rain and storm alerts", isOn: $weatherAlerts)
                Toggle("Heart rate instead", isOn: $showHeart)
            } header: {
                Text("Weather")
            } footer: {
                Text("During a walk LOKI shows the temperature and taps your wrist if rain or a storm is here or on the way. Your iPhone rings too. Uses the location you already allowed for walks. \u{F8FF} Weather. Data sources: weatherkit.apple.com/legal-attribution.html")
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
                Text(toast)
                    .font(walking ? .footnote.weight(.semibold) : .headline)
                    .multilineTextAlignment(.center)
                    .lineLimit(walking ? 2 : nil)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, walking ? 10 : 14).padding(.vertical, walking ? 6 : 12)
                    .frame(maxWidth: .infinity)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: walking ? 14 : 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: walking ? 14 : 22, style: .continuous).strokeBorder(Color.lokiLilac.opacity(0.5)))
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
