import SwiftUI
import SwiftData

/// Plays for about four seconds each time LOKI opens, on frosted glass over the app itself:
/// Today is underneath, blurred and tinted with your theme. A little trail of paw prints walks
/// in and stops in the middle, LOKI fades up in its place, and one dry line of dog humor appears.
/// Then the glass melts away and the app is right there. Tap anywhere to skip.
struct SplashView: View {
    let onFinish: () -> Void

    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @AppStorage(Selection.key) private var selectedID = ""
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
            ZStack {
                // Frosted glass over the real app: Today is right there underneath, blurred and
                // tinted with your theme. At the end the frost melts away and the app is just there.
                frost
                    .opacity(opening ? 0 : 1)
                    // The slab lifts toward you as it melts away.
                    .scaleEffect(opening && !reduceMotion ? 1.08 : 1)

                ZStack {
                    ForEach(0..<trail.count, id: \.self) { index in
                        let mark = trail[index]
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(Color.lokiMint.opacity(index == trail.count - 1 ? 0.9 : 0.4))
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
                            .shadow(color: .black.opacity(0.35), radius: 12)
                            .opacity(wordmark ? 1 : 0)
                            .scaleEffect(wordmark ? 1 : 0.94)
                        Text(quip)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                            .shadow(color: .black.opacity(0.4), radius: 6)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                            .opacity(line ? 1 : 0)
                            .offset(y: line ? 0 : 6)
                    }
                    .position(x: size.width / 2, y: size.height * 0.45)
                }
                // The words melt with the glass: they grow, soften and fade as the app comes through.
                .opacity(opening ? 0 : 1)
                .scaleEffect(opening && !reduceMotion ? 1.12 : 1)
                .blur(radius: opening && !reduceMotion ? 14 : 0)
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .allowsHitTesting(!opening)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("LOKI. \(quip)")
        .accessibilityAddTraits(.isHeader)
        .task { await play() }
    }

    /// The glass: a thick slab of frosted Liquid Glass covering the whole screen, edge to edge. The app underneath is softened by the frost and bends at the slab's rim, where real
    /// glass refracts. A band of light sweeps across it once. Frosted material before iOS 26.
    @State private var sheen = false

    @ViewBuilder
    private var frost: some View {
        GeometryReader { geo in
            // Edge to edge, with corners that follow the screen's own rounded corners.
            let slab = RoundedRectangle(cornerRadius: 56, style: .continuous)
            ZStack {
                Color.black.opacity(0.12)
                if LiquidGlass.supported {
                    if #available(iOS 26.0, *) {
                        Color.clear
                            .glassEffect(.regular.tint(Color.lokiMint.opacity(0.1)), in: slab)
                            
                    }
                } else {
                    slab.fill(.ultraThinMaterial)
                }
                // Light catching the glass: a soft band that sweeps across once.
                LinearGradient(colors: [.clear, .white.opacity(0.16), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: geo.size.width * 0.5)
                    .rotationEffect(.degrees(20))
                    .offset(x: sheen ? geo.size.width : -geo.size.width)
                    .blendMode(.plusLighter)
                    .mask(slab)
                    .allowsHitTesting(false)
                // A bright rim, like the edge of a pane catching the light.
                slab
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.05), .white.opacity(0.2)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                    
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 2.2).delay(0.6)) { sheen = true }
            }
        }
        .ignoresSafeArea()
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
        let duration = reduceMotion ? 0.35 : 0.9
        withAnimation(reduceMotion ? .easeOut(duration: duration) : .easeInOut(duration: duration)) { opening = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) { onFinish() }
    }
}
