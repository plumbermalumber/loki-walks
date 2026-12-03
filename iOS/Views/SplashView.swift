import SwiftUI
import SwiftData

/// Plays for about a second each time LOKI opens. The iPhone's own launch screen has to be a still
/// image, so this picks up from it: the LOKI wordmark rises, your own dog pops up (their real photo,
/// lifted out on this iPhone), then the whole thing zooms through to the app. With Liquid Glass on,
/// a glass lens swells over the app and melts away instead. Tap to skip.
struct SplashView: View {
    let onFinish: () -> Void

    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @AppStorage(Selection.key) private var selectedID = ""
    @AppStorage(LiquidGlass.key) private var liquid = false
    @AppStorage(DogArt.animateKey) private var animatePhotos = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var art = DogArt.shared
    @State private var shown = false
    @State private var dogUp = false
    @State private var leaving = false
    @State private var finished = false

    private var dog: Dog? { dogs.first { $0.id.uuidString == selectedID } ?? dogs.first }
    private var useGlass: Bool { liquid && LiquidGlass.supported && !reduceMotion }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                    .opacity(leaving ? 0 : 1)

                if useGlass { lens(geo.size) }

                VStack(spacing: 18) {
                    dogPicture
                        .frame(height: 170)
                        .scaleEffect(dogUp ? 1 : 0.2, anchor: .bottom)
                        .offset(y: dogUp ? 0 : 50)
                        .opacity(dogUp ? 1 : 0)
                    Text("LOKI")
                        .font(.system(size: 68, weight: .black, design: .rounded))
                        .tracking(shown ? 10 : 2)
                        .foregroundStyle(LinearGradient(colors: [.lokiMint, .lokiSky, .lokiLilac],
                                                        startPoint: .leading, endPoint: .trailing))
                        .scaleEffect(shown ? 1 : 0.85)
                        .opacity(shown ? 1 : 0)
                    Text("Walks, play and everything in between")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .opacity(shown ? 1 : 0)
                }
                // Zoom through: the content rushes toward you and blurs as the app appears.
                .scaleEffect(leaving && !reduceMotion ? 2.4 : 1)
                .blur(radius: leaving && !reduceMotion ? 18 : 0)
                .opacity(leaving ? 0 : 1)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .allowsHitTesting(!leaving)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("LOKI")
        .accessibilityAddTraits(.isHeader)
        .task { await play() }
    }

    /// The real dog, lifted out of their photo when that's ready, otherwise their photo or a paw.
    @ViewBuilder
    private var dogPicture: some View {
        if let dog, animatePhotos, let cutout = art.cutout(for: dog) {
            Image(uiImage: cutout).resizable().scaledToFit()
                .shadow(color: Color.lokiMint.opacity(0.45), radius: 24)
        } else if let dog, dog.photo != nil {
            DogAvatar(dog: dog, size: 140)
                .shadow(color: Color.lokiMint.opacity(0.45), radius: 24)
        } else {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 90, weight: .bold))
                .foregroundStyle(Color.lokiMint)
        }
    }

    /// A drop of Liquid Glass that swells past the edges of the screen, bending the app beneath it, then fades.
    @ViewBuilder
    private func lens(_ size: CGSize) -> some View {
        if #available(iOS 26.0, *) {
            let side = max(size.width, size.height)
            Circle()
                .fill(Color.lokiMint.opacity(0.04))
                .glassEffect(.regular.tint(Color.lokiMint.opacity(0.12)), in: Circle())
                .frame(width: side * 0.45, height: side * 0.45)
                .scaleEffect(leaving ? 3.2 : (shown ? 1 : 0.4))
                .opacity(leaving ? 0 : (shown ? 1 : 0))
        }
    }

    private func play() async {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.25)) { shown = true; dogUp = true }
            try? await Task.sleep(for: .seconds(0.7))
            finish()
            return
        }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { shown = true }
        try? await Task.sleep(for: .seconds(0.2))
        // Pops up with a little bounce, like a dog hearing "walk".
        withAnimation(.spring(response: 0.45, dampingFraction: 0.5)) { dogUp = true }
        try? await Task.sleep(for: .seconds(0.85))
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        let duration = reduceMotion ? 0.3 : 0.55
        withAnimation(reduceMotion ? .easeOut(duration: duration) : .easeIn(duration: duration)) { leaving = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) { onFinish() }
    }
}
