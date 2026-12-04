import SwiftUI
import SwiftData

/// Plays for about four seconds each time LOKI opens. The iPhone's own launch screen has to be a
/// plain still, so this picks up from it, calmly: a little trail of paw prints walks in from the edge
/// and stops in the middle, LOKI fades up in its place, and one dry line of dog humor appears.
/// Then a soft circle opens from the center onto the app. With Liquid Glass on, the edge of
/// that circle is a ring of glass. Tap anywhere to skip.
struct SplashView: View {
    let onFinish: () -> Void

    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @AppStorage(Selection.key) private var selectedID = ""
    @AppStorage(LiquidGlass.key) private var liquid = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var steps = 0
    @State private var wordmark = false
    @State private var line = false
    @State private var opening = false
    @State private var finished = false
    @State private var quip = ""

    private var dogName: String {
        (dogs.first { $0.id.uuidString == selectedID } ?? dogs.first)?.name ?? "your dog"
    }

    /// Short, dry, and a little honest about privacy. One is picked at random each launch.
    private var quips: [String] {
        [
            "Locating the leash. It's always the last place you look.",
            "\(dogName) has been informed. \(dogName) is already at the door.",
            "Counting sniffs. Rounding up, as usual.",
            "Your data stays on this phone. \(dogName) checked.",
            "Warming up the good-boy-o-meter. Reading: very.",
            "No ads, no tracking. Just walks and the occasional squirrel.",
            "Untangling the leash. This may take a moment.",
            "Checking the weather. \(dogName) doesn't care. Going anyway.",
            "Stretching. Mostly \(dogName). A little you.",
            "Every walk counts. Every sniff too, apparently."
        ]
    }

    /// Four paw prints walking in from the lower left toward the center, left, right, left, right.
    private let trail: [(x: CGFloat, y: CGFloat, angle: Double)] = [
        (-0.30, 0.16, 28), (-0.20, 0.06, 18), (-0.10, 0.07, 32), (0.0, -0.02, 22)
    ]

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let radius = opening && !reduceMotion ? hypot(size.width, size.height) : 0.1
            ZStack {
                // Black curtain with a circle cut out of the middle that grows to reveal the app.
                Color.black
                    .mask {
                        Rectangle()
                            .overlay {
                                Circle()
                                    .frame(width: radius * 2, height: radius * 2)
                                    .blendMode(.destinationOut)
                            }
                            .compositingGroup()
                    }
                if liquid && LiquidGlass.supported && !reduceMotion { glassRing(radius: radius) }

                ZStack {
                    ForEach(0..<trail.count, id: \.self) { index in
                        let mark = trail[index]
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(Color.lokiMint.opacity(index == trail.count - 1 ? 0.9 : 0.35))
                            .rotationEffect(.degrees(mark.angle))
                            .position(x: size.width * (0.5 + mark.x), y: size.height * (0.44 + mark.y))
                            .opacity(steps > index && !wordmark ? 1 : 0)
                            .scaleEffect(steps > index ? 1 : 0.6)
                    }
                    VStack(spacing: 14) {
                        Text("LOKI")
                            .font(.system(size: 64, weight: .heavy, design: .rounded))
                            .tracking(wordmark ? 12 : 30)
                            .foregroundStyle(LinearGradient(colors: [.lokiMint, .lokiSky], startPoint: .leading, endPoint: .trailing))
                            .opacity(wordmark ? 1 : 0)
                            .scaleEffect(wordmark ? 1 : 0.94)
                        Text(quip)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white.opacity(0.7))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                            .opacity(line ? 1 : 0)
                            .offset(y: line ? 0 : 6)
                    }
                    .position(x: size.width / 2, y: size.height * 0.45)
                }
                .opacity(opening ? 0 : 1)
                .scaleEffect(opening && !reduceMotion ? 1.06 : 1)
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
        // With Reduce Motion, a simple fade instead of the opening circle.
        .opacity(reduceMotion && opening ? 0 : 1)
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .allowsHitTesting(!opening)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("LOKI. \(quip)")
        .accessibilityAddTraits(.isHeader)
        .task { await play() }
    }

    /// A thin ring of Liquid Glass riding the edge of the opening circle.
    @ViewBuilder
    private func glassRing(radius: CGFloat) -> some View {
        if #available(iOS 26.0, *) {
            Color.clear
                .glassEffect(.regular.tint(Color.lokiMint.opacity(0.15)), in: Circle().stroke(lineWidth: 26))
                .frame(width: radius * 2 + 26, height: radius * 2 + 26)
                .opacity(opening ? 0.9 : 0)
                .allowsHitTesting(false)
        }
    }

    private func play() async {
        quip = quips.randomElement() ?? ""
        if reduceMotion {
            wordmark = true
            line = true
            try? await Task.sleep(for: .seconds(2.6))
            finish()
            return
        }
        // Let the iPhone's launch screen hand over first, or the first steps happen out of sight.
        try? await Task.sleep(for: .seconds(0.25))
        // Pad, pad, pad, pad. Each print gets a beat on screen so you actually see the walk.
        for index in 1...trail.count {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { steps = index }
            try? await Task.sleep(for: .seconds(0.28))
        }
        // The trail rests a moment, then LOKI rises in its place.
        try? await Task.sleep(for: .seconds(0.35))
        withAnimation(.easeOut(duration: 0.55)) { wordmark = true }
        try? await Task.sleep(for: .seconds(0.3))
        withAnimation(.easeOut(duration: 0.4)) { line = true }
        // Long enough to read the line without rushing.
        try? await Task.sleep(for: .seconds(2.6))
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        let duration = reduceMotion ? 0.35 : 0.75
        withAnimation(reduceMotion ? .easeOut(duration: duration) : .easeInOut(duration: duration)) { opening = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) { onFinish() }
    }
}
