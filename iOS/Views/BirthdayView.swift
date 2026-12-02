import SwiftUI

/// Shown once, the first time LOKI opens on a dog's birthday.
/// The message changes every year, and the animation is drawn by the app (no AI).
struct BirthdayView: View {
    let dog: Dog
    var onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var shown = false

    private var age: Int {
        guard let birthday = dog.birthday else { return 0 }
        return Calendar.current.dateComponents([.year], from: birthday, to: .now).year ?? 0
    }

    private static let lines = [
        "Officially one trip around the sun. Every squirrel has been notified.",
        "Two years of excellent sniffing. Truly a professional.",
        "Three! Old enough to know better, young enough not to care.",
        "Four years of being a very good dog. The paperwork checks out.",
        "Five! Half a decade of zoomies, naps and stolen socks.",
        "Six years of unconditional love. And at least six missing shoes.",
        "Seven: wise, distinguished, still extremely into the mail carrier.",
        "Eight years. A gentleman or lady of leisure. Naps are earned.",
        "Nine years of loyalty. The couch is legally theirs now.",
        "Ten! A full decade of best friend. Treat budget: doubled.",
        "Another year of being the goodest. Experts agree."
    ]

    private var message: String {
        guard age > 0 else { return "Happy birthday! Extra sniffs are mandatory today." }
        return Self.lines[min(age, Self.lines.count) - 1]
    }

    private var ordinal: String {
        guard age > 0 else { return "" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        return (formatter.string(from: NSNumber(value: age)) ?? "\(age)") + " "
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            if !reduceMotion { confetti }
            VStack(spacing: 18) {
                Spacer()
                ZStack {
                    DogAvatar(dog: dog, size: 150)
                        .shadow(color: Color.lokiButter.opacity(0.5), radius: 30)
                    Image(systemName: "birthday.cake.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(Color.lokiButter)
                        .symbolEffect(.bounce, value: shown)
                        .offset(x: 62, y: 58)
                }
                .scaleEffect(shown ? 1 : 0.5)
                Text("Happy \(ordinal)birthday, \(dog.name)!")
                    .font(.largeTitle.weight(.heavy))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.lokiButter)
                Text(message)
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.85))
                Text("Any walk today earns the Birthday Zoomies badge.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.lokiMint)
                Spacer()
                Button("Let's celebrate") { onClose() }
                    .buttonStyle(TintedButtonStyle(tint: .lokiButter))
            }
            .padding(28)
            .opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { shown = true } }
    }

    /// Confetti falling and spinning, drawn every frame.
    private var confetti: some View {
        let colors: [Color] = [.lokiButter, .lokiMint, .lokiSky, .lokiLilac, .lokiPeach, .lokiCoral]
        return TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(start)
            Canvas { canvas, size in
                for i in 0..<60 {
                    let seed = Double(i)
                    let speed = 70 + (seed * 37).truncatingRemainder(dividingBy: 90)
                    let x = (seed * 61).truncatingRemainder(dividingBy: size.width) + sin(t * 1.5 + seed) * 18
                    let y = (t * speed + seed * 47).truncatingRemainder(dividingBy: size.height + 40) - 20
                    let angle = Angle.radians(t * 3 + seed)
                    var piece = canvas
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: angle)
                    piece.fill(Path(CGRect(x: -4, y: -7, width: 8, height: 14)), with: .color(colors[i % colors.count]))
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
