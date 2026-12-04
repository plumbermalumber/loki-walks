import SwiftUI

/// A tiny cartoon at the end of a walk. One of ten, picked at random each time.
/// Built from SF Symbols, drawn on the watch, looping every few seconds.
struct SummaryScene: View {
    enum Style: Int, CaseIterable {
        case stroll, chaseTrip, fetch, zoomies, nap, puddle, bird, highFive, wag, leaves

        var name: String {
            switch self {
            case .stroll: return "A person and a dog walking"
            case .chaseTrip: return "A person chases the dog, trips, and the dog runs back with kisses"
            case .fetch: return "A dog fetching a ball"
            case .zoomies: return "A dog doing zoomies"
            case .nap: return "A dog taking a nap"
            case .puddle: return "A dog splashing in a puddle"
            case .bird: return "A dog chasing a bird"
            case .highFive: return "A person and a dog jumping for joy"
            case .wag: return "A happy dog wagging"
            case .leaves: return "A dog jumping into leaves"
            }
        }

        /// Seconds per loop.
        var period: Double {
            switch self {
            case .chaseTrip: return 4.5
            case .nap: return 3.5
            case .stroll, .wag: return 1.4
            default: return 2.8
            }
        }
    }

    let style: Style
    let tint: Color
    let width: CGFloat
    let height: CGFloat
    var animating = true

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animating)) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate
            let t = animating ? (seconds / style.period).truncatingRemainder(dividingBy: 1) : 0.15
            scene(t)
        }
        .frame(width: width, height: height)
        .foregroundStyle(tint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(style.name)
    }

    // MARK: Helpers

    private var h: CGFloat { height }
    private var w: CGFloat { width }
    private var ground: CGFloat { height * 0.62 }

    /// 0...1 progress within a slice of the loop, eased.
    private func phase(_ t: Double, _ from: Double, _ to: Double) -> CGFloat {
        let x = min(1, max(0, (t - from) / (to - from)))
        return CGFloat(x * x * (3 - 2 * x))
    }

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ p: CGFloat) -> CGFloat { a + (b - a) * p }

    /// A little up-and-down for running legs.
    private func bounce(_ t: Double, speed: Double = 6, amount: CGFloat = 0.06) -> CGFloat {
        -abs(CGFloat(sin(t * .pi * 2 * speed))) * h * amount
    }

    private func symbol(_ name: String, _ size: CGFloat) -> some View {
        Image(systemName: name).font(.system(size: size, weight: .semibold))
    }

    private func dog(_ size: CGFloat, facingLeft: Bool = false) -> some View {
        symbol("dog.fill", size).scaleEffect(x: facingLeft ? -1 : 1, y: 1)
    }

    // MARK: Scenes

    @ViewBuilder
    private func scene(_ t: Double) -> some View {
        ZStack {
            switch style {
            case .stroll: stroll(t)
            case .chaseTrip: chaseTrip(t)
            case .fetch: fetch(t)
            case .zoomies: zoomies(t)
            case .nap: nap(t)
            case .puddle: puddle(t)
            case .bird: bird(t)
            case .highFive: highFive(t)
            case .wag: wag(t)
            case .leaves: leaves(t)
            }
        }
    }

    /// The original: walking together, bobbing along.
    @ViewBuilder
    private func stroll(_ t: Double) -> some View {
        let step = CGFloat(sin(t * .pi * 2))
        symbol("figure.walk", h * 0.7)
            .offset(y: step * h * 0.03)
            .position(x: w * 0.38, y: h * 0.5)
        dog(h * 0.42)
            .rotationEffect(.degrees(Double(step) * 5), anchor: .bottom)
            .offset(y: -step * h * 0.04)
            .position(x: w * 0.66, y: h * 0.64)
    }

    /// The dog bolts, the person gives chase and trips, the dog comes back and licks them better.
    @ViewBuilder
    private func chaseTrip(_ t: Double) -> some View {
        let run = phase(t, 0, 0.35)
        let trip = phase(t, 0.33, 0.45)
        let back = phase(t, 0.5, 0.68)
        let tripped = t > 0.36
        let personX = lerp(w * 0.12, w * 0.45, run)
        let dogX = t < 0.5 ? lerp(w * 0.32, w * 0.86, run) : lerp(w * 0.86, w * 0.6, back)
        // The person
        Group {
            if tripped {
                symbol("figure.fall", h * 0.6)
                    .rotationEffect(.degrees(Double(lerp(0, 70, trip))), anchor: .bottom)
            } else {
                symbol("figure.run", h * 0.6).offset(y: bounce(t))
            }
        }
        .position(x: personX, y: tripped ? lerp(h * 0.5, h * 0.62, trip) : h * 0.5)
        // The dog
        dog(h * 0.4, facingLeft: t >= 0.5)
            .offset(y: t < 0.68 ? bounce(t, speed: 8, amount: 0.07) : CGFloat(sin(t * 60)) * h * 0.02)
            .position(x: dogX, y: ground)
        // Kisses
        if t > 0.68 {
            ForEach(0..<3, id: \.self) { i in
                let p = phase(t, 0.68 + Double(i) * 0.08, 0.98)
                symbol("heart.fill", h * 0.16)
                    .foregroundStyle(Color.lokiCoral)
                    .opacity(Double(1 - p))
                    .scaleEffect(0.6 + p * 0.6)
                    .position(x: w * 0.52 + CGFloat(i - 1) * w * 0.07, y: h * 0.45 - p * h * 0.4)
            }
        }
        // A little dust cloud on the trip
        if t > 0.36 && t < 0.55 {
            symbol("aqi.low", h * 0.18)
                .opacity(Double(1 - phase(t, 0.38, 0.55)))
                .position(x: w * 0.5, y: h * 0.78)
        }
    }

    /// Ball flies, dog runs after it and trots back.
    @ViewBuilder
    private func fetch(_ t: Double) -> some View {
        let out = phase(t, 0, 0.4)
        let back = phase(t, 0.5, 0.9)
        let ballX = t < 0.5 ? lerp(w * 0.2, w * 0.9, out) : lerp(w * 0.9, w * 0.3, back)
        let arc = t < 0.5 ? sin(Double(out) * .pi) : 0
        symbol("figure.wave", h * 0.62).position(x: w * 0.13, y: h * 0.5)
        symbol("tennisball.fill", h * 0.16)
            .foregroundStyle(Color.lokiButter)
            .rotationEffect(.degrees(t * 720))
            .position(x: ballX, y: t < 0.5 ? ground - CGFloat(arc) * h * 0.5 : ground - h * 0.12)
        dog(h * 0.4, facingLeft: t >= 0.5)
            .offset(y: bounce(t, speed: 7))
            .position(x: t < 0.5 ? lerp(w * 0.32, w * 0.82, phase(t, 0.08, 0.48)) : lerp(w * 0.82, w * 0.36, back), y: ground)
    }

    /// Round and round, leaving paw prints.
    @ViewBuilder
    private func zoomies(_ t: Double) -> some View {
        let angle = t * .pi * 2
        ForEach(0..<6, id: \.self) { i in
            let a = angle - Double(i + 1) * 0.45
            symbol("pawprint.fill", h * 0.1)
                .opacity(0.5 - Double(i) * 0.08)
                .position(x: w / 2 + CGFloat(cos(a)) * w * 0.32, y: h / 2 + CGFloat(sin(a)) * h * 0.3)
        }
        dog(h * 0.38, facingLeft: sin(angle) > 0)
            .rotationEffect(.degrees(sin(angle * 2) * 10))
            .position(x: w / 2 + CGFloat(cos(angle)) * w * 0.32, y: h / 2 + CGFloat(sin(angle)) * h * 0.3)
        symbol("sparkles", h * 0.2).opacity(0.7).position(x: w / 2, y: h / 2)
    }

    /// Worn out. Z's float up.
    @ViewBuilder
    private func nap(_ t: Double) -> some View {
        let breathe = 1 + CGFloat(sin(t * .pi * 2)) * 0.04
        symbol("moon.stars.fill", h * 0.22).foregroundStyle(Color.lokiButter).position(x: w * 0.85, y: h * 0.2)
        dog(h * 0.42).scaleEffect(x: breathe, y: 1 / breathe, anchor: .bottom).position(x: w * 0.42, y: ground)
        ForEach(0..<3, id: \.self) { i in
            let p = CGFloat((t + Double(i) / 3).truncatingRemainder(dividingBy: 1))
            Text("z")
                .font(.system(size: h * (0.12 + p * 0.1), weight: .heavy, design: .rounded))
                .opacity(Double(1 - p))
                .position(x: w * 0.6 + p * w * 0.15, y: h * 0.45 - p * h * 0.4)
        }
    }

    /// A hop into a puddle. Splash.
    @ViewBuilder
    private func puddle(_ t: Double) -> some View {
        let jump = sin(Double(phase(t, 0, 0.45)) * .pi)
        let splash = phase(t, 0.42, 0.75)
        Capsule().fill(Color.lokiSky.opacity(0.35)).frame(width: w * 0.4, height: h * 0.08).position(x: w * 0.6, y: h * 0.8)
        dog(h * 0.4)
            .position(x: lerp(w * 0.2, w * 0.6, phase(t, 0, 0.45)), y: ground - CGFloat(jump) * h * 0.35)
        if t > 0.42 && t < 0.8 {
            ForEach(0..<5, id: \.self) { i in
                let a = Double(i) / 4 * .pi
                symbol("drop.fill", h * 0.1)
                    .foregroundStyle(Color.lokiSky)
                    .opacity(Double(1 - splash))
                    .position(x: w * 0.6 - CGFloat(cos(a)) * splash * w * 0.3,
                              y: h * 0.75 - CGFloat(sin(a)) * splash * h * 0.45)
            }
        }
    }

    /// A bird swoops by, the dog leaps for it and misses. Every time.
    @ViewBuilder
    private func bird(_ t: Double) -> some View {
        let fly = CGFloat(t)
        let leap = sin(Double(phase(t, 0.35, 0.65)) * .pi)
        symbol("bird.fill", h * 0.22)
            .rotationEffect(.degrees(sin(t * 40) * 8))
            .position(x: lerp(-w * 0.1, w * 1.1, fly), y: h * 0.2 + CGFloat(sin(t * 6)) * h * 0.05)
        dog(h * 0.4)
            .rotationEffect(.degrees(-leap * 20))
            .position(x: w * 0.5, y: ground - CGFloat(leap) * h * 0.3)
    }

    /// Both jump at once, sparkles where they meet.
    @ViewBuilder
    private func highFive(_ t: Double) -> some View {
        let jump = CGFloat(sin(Double(phase(t, 0.1, 0.6)) * .pi))
        symbol("figure.arms.open", h * 0.6).position(x: w * 0.34, y: h * 0.5 - jump * h * 0.15)
        dog(h * 0.4, facingLeft: true).position(x: w * 0.66, y: ground - jump * h * 0.3)
        symbol("sparkles", h * 0.26)
            .foregroundStyle(Color.lokiButter)
            .scaleEffect(jump)
            .opacity(Double(jump))
            .position(x: w * 0.5, y: h * 0.18)
    }

    /// One very happy dog. Hearts.
    @ViewBuilder
    private func wag(_ t: Double) -> some View {
        let wiggle = sin(t * .pi * 2 * 2)
        dog(h * 0.6)
            .rotationEffect(.degrees(wiggle * 7), anchor: .bottom)
            .position(x: w / 2, y: h * 0.55)
        symbol("heart.fill", h * 0.16)
            .foregroundStyle(Color.lokiCoral)
            .scaleEffect(1 + CGFloat(abs(wiggle)) * 0.25)
            .position(x: w * 0.78, y: h * 0.2)
    }

    /// Into the leaf pile. Leaves everywhere.
    @ViewBuilder
    private func leaves(_ t: Double) -> some View {
        let jump = sin(Double(phase(t, 0, 0.4)) * .pi)
        let burst = phase(t, 0.38, 0.9)
        dog(h * 0.4)
            .opacity(t > 0.4 && t < 0.75 ? 0.25 : 1)
            .position(x: lerp(w * 0.2, w * 0.55, phase(t, 0, 0.4)), y: ground - CGFloat(jump) * h * 0.3)
        ForEach(0..<6, id: \.self) { i in
            let a = Double(i) / 5 * .pi
            symbol("leaf.fill", h * 0.12)
                .foregroundStyle(i.isMultiple(of: 2) ? Color.lokiPeach : Color.lokiButter)
                .rotationEffect(.degrees(Double(burst) * 200 * (i.isMultiple(of: 2) ? 1 : -1)))
                .position(x: w * 0.55 - CGFloat(cos(a)) * burst * w * 0.35,
                          y: h * 0.75 - CGFloat(sin(a)) * burst * h * 0.5 + burst * burst * h * 0.3)
        }
    }
}

/// The countdown around the screen's edge: a trail of paw prints. A little dog walks the trail and
/// the prints behind it fade away, so when the dog gets back to the top, the screen closes.
struct PawTrailCountdown: View {
    let tint: Color
    let seconds: Double
    let start: Date
    var reduceMotion = false
    private let prints = 26

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 10
            let rect = CGRect(origin: .zero, size: geo.size).insetBy(dx: inset, dy: inset)
            let radius = ScreenShape.cornerRadius(for: geo.size) - inset
            // Starts at the top center and goes clockwise.
            let path = trail(in: rect, radius: radius)
            // Where each print sits and which way it points, worked out once.
            let marks: [(point: CGPoint, angle: Double)] = (0..<prints).map { i in
                let f = (Double(i) + 0.5) / Double(prints)
                let point = path.trimmedPath(from: 0, to: f).currentPoint ?? .zero
                let ahead = path.trimmedPath(from: 0, to: min(1, f + 0.01)).currentPoint ?? point
                return (point, Double(atan2(ahead.y - point.y, ahead.x - point.x)))
            }
            TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 1 / 30)) { context in
                let progress = min(1, context.date.timeIntervalSince(start) / seconds)
                ZStack {
                    ForEach(0..<prints, id: \.self) { i in
                        let f = (Double(i) + 0.5) / Double(prints)
                        let mark = marks[i]
                        // Left, right, left, right.
                        let side: Double = i.isMultiple(of: 2) ? 3 : -3
                        let gone = f < progress
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(tint)
                            .rotationEffect(.radians(mark.angle + .pi / 2))
                            .offset(x: -sin(mark.angle) * side, y: cos(mark.angle) * side)
                            .position(mark.point)
                            .opacity(gone ? 0 : 0.35 + 0.65 * (1 - (f - progress)))
                            .scaleEffect(gone ? 0.3 : 1)
                            .animation(.easeOut(duration: 0.35), value: gone)
                    }
                    if !reduceMotion, progress < 1 {
                        let point = path.trimmedPath(from: 0, to: max(0.001, progress)).currentPoint ?? .zero
                        let ahead = path.trimmedPath(from: 0, to: min(1, progress + 0.01)).currentPoint ?? point
                        Image(systemName: "dog.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .scaleEffect(x: ahead.x < point.x - 0.1 ? -1 : 1, y: 1)
                            .shadow(color: tint, radius: 4)
                            .position(point)
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The screen's rounded outline, starting at the top middle.
    private func trail(in rect: CGRect, radius r: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

/// The Apple Watch display has rounded corners. Apps can't read the exact radius,
/// so this estimates it from the screen size (about a quarter of the width on current models).
enum ScreenShape {
    static func cornerRadius(for size: CGSize) -> CGFloat {
        let width = min(size.width, size.height)
        guard width > 0 else { return 40 }
        return width * 0.25
    }
}
