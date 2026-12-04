import SwiftUI

/// Tiny 8-bit sprites, drawn pixel by pixel. "." is see-through; each other letter is a color.
struct PixelSprite: View {
    let rows: [String]
    let pixel: CGFloat
    let palette: [Character: Color]
    var flipped = false

    private var columns: Int { rows.map(\.count).max() ?? 0 }

    var body: some View {
        Canvas { context, _ in
            // One path per color, so each frame is a handful of fills, not one per pixel.
            var paths: [Character: Path] = [:]
            for (y, row) in rows.enumerated() {
                for (x, char) in row.enumerated() where char != "." {
                    let col = flipped ? columns - 1 - x : x
                    paths[char, default: Path()].addRect(
                        CGRect(x: CGFloat(col) * pixel, y: CGFloat(y) * pixel, width: pixel + 0.3, height: pixel + 0.3))
                }
            }
            for (char, path) in paths {
                if let color = palette[char] { context.fill(path, with: .color(color)) }
            }
        }
        .frame(width: CGFloat(columns) * pixel, height: CGFloat(rows.count) * pixel)
    }
}

enum Sprites {
    static let dogA = [
        "..........XX..",
        ".........XXXXD",
        "X........XDXX.",
        ".X......XXXX..",
        "..XXXXXXXXX...",
        "..XXXXXXXXX...",
        "..X.X....X.X..",
        ".X...X..X...X.",
    ]
    static let dogB = [
        "..........XX..",
        ".........XXXXD",
        ".........XDXX.",
        "XX......XXXX..",
        "..XXXXXXXXX...",
        "..XXXXXXXXX...",
        "...XX....XX...",
        "...X.X...X.X..",
    ]
    static let dogSit = [
        "......XX..",
        ".....XXXXD",
        ".....XDXX.",
        "X...XXXX..",
        ".X.XXXXX..",
        "..XXXXXX..",
        "..XXXXXX..",
        "..XX..XX..",
    ]
    static let squirrelA = [
        ".BBB......",
        "BBBBB.....",
        "BB..B..OO.",
        "BB..B.OODO",
        ".B...OOOO.",
        "..B.OOOO..",
        "...OOOOO..",
        "...O..O...",
    ]
    static let squirrelB = [
        "..BBB.....",
        ".BBBBB....",
        "BB...B.OO.",
        "BB...BOODO",
        ".BB..OOOO.",
        "...BOOOO..",
        "...OOOOO..",
        "....OO....",
    ]
    static let personA = [
        "...SS...",
        "...SS...",
        "..SSSS..",
        ".S.SS.S.",
        "S..SS..S",
        "...SS...",
        "..S..S..",
        ".S....S.",
        "S......S",
    ]
    static let personB = [
        "...SS...",
        "...SS...",
        "..SSSS..",
        "..SSSS..",
        "...SS...",
        "...SS...",
        "...SS...",
        "...S.S..",
        "..S...S.",
    ]
    static let ball = [
        ".YYY.",
        "YYYYY",
        "YGYYY",
        "YYYYY",
        ".YYY.",
    ]
    static let heart = [
        ".RR.RR.",
        "RRRRRRR",
        "RRRRRRR",
        ".RRRRR.",
        "..RRR..",
        "...R...",
    ]
    static let bone = [
        "WW.....WW",
        "WWWWWWWWW",
        "WWWWWWWWW",
        "WW.....WW",
    ]
    static let frisbee = [
        "..PPP..",
        "PPPPPPP",
        ".PPPPP.",
    ]
}

/// A little 8-bit show across the whole watch screen after a walk. Characters run off one edge
/// and pop back in on the opposite side, top and bottom too. They keep moving, so nothing parks on the words.
struct ScreenRomp: View {
    enum Style: CaseIterable {
        case squirrelChase, ballChase, runBuddies, petHearts, laserTag, boneToss, frisbeeLeap, zoomieLoop

        var name: String {
            switch self {
            case .squirrelChase: return "A dog chasing a squirrel around the screen"
            case .ballChase: return "A dog chasing a bouncing ball"
            case .runBuddies: return "A person running with their dog"
            case .petHearts: return "A dog getting pets, with little hearts floating up"
            case .laserTag: return "A dog chasing a laser dot"
            case .boneToss: return "A bone thrown so high it comes back from below"
            case .frisbeeLeap: return "A dog leaping for a frisbee"
            case .zoomieLoop: return "A dog doing zoomies around the edge of the screen"
            }
        }
    }

    let style: Style
    let tint: Color
    var animating = true
    /// Built once, not on every frame.
    private let palette: [Character: Color]
    @State private var start = Date()

    init(style: Style, tint: Color, animating: Bool = true) {
        self.style = style
        self.tint = tint
        self.animating = animating
        palette = ["X": tint, "D": .black, "O": .orange, "B": Color(red: 0.55, green: 0.33, blue: 0.18),
                   "S": .white, "Y": .lokiButter, "G": .white, "R": .lokiCoral, "W": .white, "P": .lokiLilac]
    }
    /// Which way this show travels: a random diagonal each time, never straight up or across.
    @State private var heading: Double = {
        let base = [35.0, 145.0, 215.0, 325.0].randomElement()!
        return (base + Double.random(in: -15...15)) * .pi / 180
    }()

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1 / 20, paused: !animating)) { context in
                let s = animating ? context.date.timeIntervalSince(start) : 0.5
                ZStack(alignment: .topLeading) {
                    scene(s, geo.size)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(style.name)
    }

    // MARK: Helpers

    private func pixel(_ size: CGSize) -> CGFloat { max(1.8, size.width / 95) }

    /// Off one side, back in on the other.
    private func wrap(_ value: CGFloat, span: CGFloat, margin: CGFloat = 30) -> CGFloat {
        let total = span + margin * 2
        var r = (value + margin).truncatingRemainder(dividingBy: total)
        if r < 0 { r += total }
        return r - margin
    }

    private func frame(_ s: Double, _ fps: Double = 8) -> Bool { Int(s * fps) % 2 == 0 }

    private func dog(_ s: Double, _ p: CGFloat, left: Bool = false) -> some View {
        PixelSprite(rows: frame(s) ? Sprites.dogA : Sprites.dogB, pixel: p, palette: palette, flipped: left)
    }

    private func person(_ s: Double, _ p: CGFloat, left: Bool = false) -> some View {
        PixelSprite(rows: frame(s, 6) ? Sprites.personA : Sprites.personB, pixel: p, palette: palette, flipped: left)
    }

    private func sprite(_ rows: [String], _ p: CGFloat, left: Bool = false) -> some View {
        PixelSprite(rows: rows, pixel: p, palette: palette, flipped: left)
    }

    /// A path that wanders the whole screen in this show's direction, with a gentle weave.
    /// Off any edge, back in on the opposite one. `delay` puts a chaser a little behind on the same path.
    private func roam(_ s: Double, _ size: CGSize, speed: CGFloat = 0.32, delay: Double = 0) -> CGPoint {
        let t = s - delay
        let v = size.width * speed
        let x = CGFloat(t) * CGFloat(cos(heading)) * v + size.width * 0.5 + CGFloat(sin(t * 1.3)) * size.width * 0.08
        let y = CGFloat(t) * CGFloat(sin(heading)) * v + size.height * 0.35 + CGFloat(sin(t * 1.7)) * size.height * 0.08
        return CGPoint(x: wrap(x, span: size.width), y: wrap(y, span: size.height))
    }

    private var goingLeft: Bool { cos(heading) < 0 }

    // MARK: Scenes

    @ViewBuilder
    private func scene(_ s: Double, _ size: CGSize) -> some View {
        let p = pixel(size)
        switch style {
        case .squirrelChase:
            // The squirrel leads, the dog right behind, all over the screen.
            let squirrel = roam(s, size, speed: 0.38)
            let dogAt = roam(s, size, speed: 0.38, delay: 0.5)
            sprite(frame(s, 10) ? Sprites.squirrelA : Sprites.squirrelB, p, left: goingLeft)
                .position(x: squirrel.x, y: squirrel.y - abs(sin(s * 7)) * p * 3)
            dog(s, p, left: goingLeft)
                .position(x: dogAt.x, y: dogAt.y - abs(sin(s * 6)) * p * 2)

        case .ballChase:
            // A ball bounces along, the dog chasing it.
            let ball = roam(s, size, speed: 0.4)
            let dogAt = roam(s, size, speed: 0.4, delay: 0.55)
            sprite(Sprites.ball, p).position(x: ball.x, y: ball.y - abs(sin(s * 5)) * p * 7)
            dog(s, p, left: goingLeft).position(dogAt)

        case .runBuddies:
            // A person and their dog jogging together, the dog a step ahead.
            let runner = roam(s, size, speed: 0.26)
            let dogAt = roam(s, size, speed: 0.26, delay: -0.35)
            person(s, p, left: goingLeft).position(runner)
            dog(s, p, left: goingLeft).position(x: dogAt.x, y: dogAt.y + p * 2)

        case .petHearts:
            // A slow stroll with pets along the way. Hearts float up off the top and back in from the bottom.
            let walker = roam(s, size, speed: 0.12)
            sprite(Sprites.personB, p, left: goingLeft).position(walker)
            sprite(Sprites.dogSit, p, left: goingLeft)
                .position(x: walker.x + (goingLeft ? -p * 11 : p * 11), y: walker.y + p * 2 + CGFloat(sin(s * 6)) * p * 0.4)
            ForEach(0..<5, id: \.self) { i in
                let speed = size.height * (0.16 + 0.03 * CGFloat(i))
                let y = wrap(size.height - CGFloat(s) * speed - CGFloat(i) * size.height * 0.22, span: size.height, margin: 14)
                let x = size.width * (0.12 + 0.19 * CGFloat(i)) + CGFloat(sin(s * 2 + Double(i))) * p * 4
                sprite(Sprites.heart, p * (i % 2 == 0 ? 1 : 0.8)).position(x: x, y: y).opacity(0.85)
            }

        case .laserTag:
            // A laser dot zips around the screen, bouncing off the edges. The dog is always a moment behind it.
            let dot = laserDot(s, size)
            let chase = laserDot(s - 0.6, size)
            Circle().fill(Color.red).frame(width: p * 3, height: p * 3)
                .shadow(color: .red, radius: 4)
                .position(dot)
            dog(s, p, left: dot.x < chase.x).position(chase)

        case .boneToss:
            // A spinning bone flies across the screen and wraps around, the dog leaping after it.
            let bone = roam(s, size, speed: 0.45)
            let dogAt = roam(s, size, speed: 0.45, delay: 0.5)
            sprite(Sprites.bone, p).rotationEffect(.degrees(s * 360)).position(bone)
            dog(s, p, left: goingLeft).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 4)) * p * 5)

        case .frisbeeLeap:
            // A frisbee sails in waves, the dog leaping after it.
            let disc = roam(s, size, speed: 0.42)
            let dogAt = roam(s, size, speed: 0.42, delay: 0.5)
            sprite(Sprites.frisbee, p).rotationEffect(.degrees(sin(s * 3) * 15))
                .position(x: disc.x, y: disc.y + CGFloat(sin(s * 3)) * p * 5)
            dog(s, p, left: goingLeft).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 3)) * p * 6)

        case .zoomieLoop:
            // Full zoomies: round and round the edge of the screen.
            let point = edgePoint(CGFloat(s) * 0.22, size)
            dog(s, p, left: point.left)
                .rotationEffect(.degrees(point.angle))
                .position(x: point.x, y: point.y)
        }
    }

    private func laserDot(_ s: Double, _ size: CGSize) -> CGPoint {
        CGPoint(x: bounceCoord(CGFloat(max(0, s)) * size.width * 0.55, size.width - 10) + 5,
                y: bounceCoord(CGFloat(max(0, s)) * size.height * 0.41 + size.height * 0.3, size.height - 10) + 5)
    }

    /// Bounces back and forth between 0 and `limit`.
    private func bounceCoord(_ value: CGFloat, _ limit: CGFloat) -> CGFloat {
        let r = value.truncatingRemainder(dividingBy: limit * 2)
        return r < limit ? r : limit * 2 - r
    }

    /// A spot along the screen's edge, going clockwise. `t` counts laps.
    private func edgePoint(_ t: CGFloat, _ size: CGSize) -> (x: CGFloat, y: CGFloat, angle: Double, left: Bool) {
        let inset: CGFloat = 14
        let w = size.width - inset * 2, h = size.height - inset * 2
        let perimeter = 2 * (w + h)
        var d = (t.truncatingRemainder(dividingBy: 1)) * perimeter
        if d < w { return (inset + d, inset, 0, false) }
        d -= w
        if d < h { return (size.width - inset, inset + d, 90, false) }
        d -= h
        if d < w { return (size.width - inset - d, size.height - inset, 0, true) }
        d -= w
        return (inset, size.height - inset - d, -90, false)
    }
}
