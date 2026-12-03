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

    var body: some View {
        NavigationStack {
            TabView(selection: $page) {
                // Order: Walk, Pee & Poop, Play, Jog, Mood.
                ForEach([ActivityKind.walk, .bathroom, .play, .jog]) { kind in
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
                        Text(model.dogLabel).font(.footnote.weight(.bold)).lineLimit(1)
                    }
                    .accessibilityLabel("Dogs: \(model.dogLabel). Change")
                }
            }
            .sheet(isPresented: $showingDogs) { DogPickerView() }
        }
    }
}

/// All seven moods on one small screen: a ring of little orbs around a big center button.
/// Tap an orb to pick it (the center shows it), then tap the center to log.
struct MoodPage: View {
    @Environment(WatchModel.self) private var model
    @AppStorage("watch.lastMood") private var lastRaw = DogMood.happy.rawValue
    @State private var picked: DogMood = .happy
    @State private var logged = 0

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let orb = max(26, size * 0.2)
            let radius = size / 2 - orb / 2 - 2
            ZStack {
                Circle()
                    .strokeBorder(picked.color.opacity(0.25), lineWidth: 1)
                    .frame(width: radius * 2, height: radius * 2)
                ForEach(Array(DogMood.allCases.enumerated()), id: \.element) { index, mood in
                    let angle = Angle.degrees(Double(index) / Double(DogMood.allCases.count) * 360 - 90)
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { picked = mood }
                    } label: {
                        Image(systemName: mood.symbol)
                            .font(.system(size: orb * 0.45, weight: .semibold))
                            .foregroundStyle(picked == mood ? Color.black.opacity(0.8) : mood.color)
                            .frame(width: orb, height: orb)
                            .background(Circle().fill(picked == mood ? mood.color : mood.color.opacity(0.18)))
                            .scaleEffect(picked == mood ? 1.12 : 1)
                    }
                    .buttonStyle(.plain)
                    .offset(x: cos(angle.radians) * radius, y: sin(angle.radians) * radius)
                    .accessibilityLabel(mood.title)
                    .accessibilityAddTraits(picked == mood ? .isSelected : [])
                }
                Button {
                    model.logMood(picked)
                    lastRaw = picked.rawValue
                    logged += 1
                } label: {
                    VStack(spacing: 1) {
                        Image(systemName: picked.symbol)
                            .font(.system(size: size * 0.14, weight: .bold))
                            .symbolEffect(.bounce, value: logged)
                        Text(picked.title)
                            .font(.system(size: size * 0.09, weight: .heavy, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text("Log")
                            .font(.system(size: size * 0.065, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .foregroundStyle(picked.color)
                    .frame(width: size * 0.44, height: size * 0.44)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(picked.color.opacity(0.6), lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .disabled(model.snapshot.dogs.isEmpty)
                .accessibilityLabel("Log \(picked.title.lowercased()) mood")
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .sensoryFeedback(.selection, trigger: picked)
        .onAppear { picked = DogMood(rawValue: lastRaw) ?? .happy }
    }
}

struct ActivityPage: View {
    let kind: ActivityKind
    @Environment(WatchModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: kind.symbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(kind.color)
                .frame(width: 62, height: 62)
                .background(.ultraThinMaterial, in: Circle())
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
                Button("Start") { model.start(kind) }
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

    var body: some View {
        List {
            Section("Who's coming?") {
                ForEach(model.snapshot.dogs) { dog in
                    Button {
                        model.toggleDog(dog.id)
                    } label: {
                        HStack {
                            Text(dog.name)
                            Spacer()
                            if model.selectedDogs.contains(dog) {
                                Image(systemName: "checkmark").foregroundStyle(Color.lokiMint)
                            }
                        }
                    }
                }
            }
            Section {
                Toggle("Count for me too", isOn: $saveToHealth)
            } footer: {
                Text("Also saves walks to your Apple Health, so they count toward your own activity.")
            }
        }
    }
}

/// A short message, like "Pee logged. Hydrant secured."
/// Shown as a card over a dimmed screen, so it never sits on top of other text or buttons.
/// Tap to close it sooner.
struct ToastView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        ZStack {
            if let toast = model.toast {
                Color.black.opacity(0.6)
                    .ignoresSafeArea()
                    .transition(.opacity)
                Text(toast)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.lokiLilac.opacity(0.5)))
                    .padding(.horizontal, 6)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                    .task(id: toast) {
                        try? await Task.sleep(for: .seconds(2.4))
                        withAnimation { model.toast = nil }
                    }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation { model.toast = nil } }
        .allowsHitTesting(model.toast != nil)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: model.toast)
        .accessibilityAddTraits(.isStaticText)
    }
}
