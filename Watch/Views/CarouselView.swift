import SwiftUI

/// One activity per screen. Turn the Digital Crown to move between them.
struct CarouselView: View {
    @Environment(WatchModel.self) private var model
    @State private var page: ActivityKind = .walk
    @State private var showingDogs = false

    var body: some View {
        NavigationStack {
            TabView(selection: $page) {
                // Order: Walk, Pee & Poop, Play, Jog.
                ForEach([ActivityKind.walk, .bathroom, .play, .jog]) { kind in
                    ActivityPage(kind: kind)
                        .tag(kind)
                }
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

struct ToastView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        if let toast = model.toast {
            Text(toast)
                .font(.footnote.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.lokiLilac.opacity(0.4)))
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: toast) {
                    try? await Task.sleep(for: .seconds(2.4))
                    withAnimation { model.toast = nil }
                }
        }
    }
}
