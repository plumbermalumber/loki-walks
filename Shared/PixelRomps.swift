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
            for (y, row) in rows.enumerated() {
                for (x, char) in row.enumerated() where char != "." {
                    guard let color = palette[char] else { continue }
                    let col = flipped ? columns - 1 - x : x
                    let rect = CGRect(x: CGFloat(col) * pixel, y: CGFloat(y) * pixel, width: pixel + 0.3, height: pixel + 0.3)
                    context.fill(Path(rect), with: .color(color))
                }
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
/// and pop back in on the other side. Moving things may cross the words; nothing stops on top of them.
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
    @State private var start = Date()

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1 / 24, paused: !animating)) { context in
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

    private var palette: [Character: Color] {
        ["X": tint, "D": .black, "O": .orange, "B": Color(red: 0.55, green: 0.33, blue: 0.18),
         "S": .white, "Y": .lokiButter, "G": .white, "R": .lokiCoral, "W": .white, "P": .lokiLilac]
    }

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

    /// The strip along the top, beside the clock, where runners pass by.
    private func lane(_ size: CGSize) -> CGFloat { size.height * 0.1 }

    // MARK: Scenes

    @ViewBuilder
    private func scene(_ s: Double, _ size: CGSize) -> some View {
        let p = pixel(size)
        switch style {
        case .squirrelChase:
            // Running left: the squirrel first, the dog close behind. Off the left, back from the right.
            let x = wrap(size.width - CGFloat(s) * size.width * 0.45, span: size.width)
            let hop = -abs(sin(s * 7)) * p * 3
            sprite(frame(s, 10) ? Sprites.squirrelA : Sprites.squirrelB, p, left: true)
                .position(x: x, y: lane(size) + hop)
            dog(s, p, left: true)
                .position(x: wrap(x + p * 26, span: size.width), y: lane(size) - abs(sin(s * 6)) * p * 2)

        case .ballChase:
            // A ball bounces to the right, the dog right behind it.
            let x = wrap(CGFloat(s) * size.width * 0.4, span: size.width)
            let bounceY = lane(size) - abs(sin(s * 4)) * size.height * 0.09 + size.height * 0.05
            sprite(Sprites.ball, p).position(x: x, y: bounceY)
            dog(s, p).position(x: wrap(x - p * 22, span: size.width), y: lane(size) + size.height * 0.04)

        case .runBuddies:
            // A person and their dog jogging together, along the top.
            let x = wrap(CGFloat(s) * size.width * 0.3, span: size.width)
            person(s, p).position(x: x, y: lane(size) - p)
            dog(s, p).position(x: wrap(x + p * 14, span: size.width), y: lane(size) + p * 1.5)

        case .petHearts:
            // Pets in the top corner. Hearts float up off the top and drift back in from the bottom.
            let pat = CGFloat(sin(s * 6)) * p
            sprite(Sprites.personB, p).position(x: size.width * 0.14, y: lane(size) - p)
            sprite(Sprites.dogSit, p).position(x: size.width * 0.14 + p * 11, y: lane(size) + p + pat * 0.3)
            ForEach(0..<5, id: \.self) { i in
                let speed = size.height * (0.16 + 0.03 * CGFloat(i))
                let y = wrap(size.height - CGFloat(s) * speed - CGFloat(i) * size.height * 0.22, span: size.height, margin: 14)
                let x = size.width * (0.12 + 0.19 * CGFloat(i)) + CGFloat(sin(s * 2 + Double(i))) * p * 4
                sprite(Sprites.heart, p * (i % 2 == 0 ? 1 : 0.8)).position(x: x, y: y).opacity(0.85)
            }

        case .laserTag:
            // A laser dot zips around the whole screen, bouncing off the edges. The dog chases along the top.
            let dx = bounceCoord(CGFloat(s) * size.width * 0.55, size.width - 10) + 5
            let dy = bounceCoord(CGFloat(s) * size.height * 0.41, size.height - 10) + 5
            Circle().fill(Color.red).frame(width: p * 3, height: p * 3)
                .shadow(color: .red, radius: 4)
                .position(x: dx, y: dy)
            let dogX = min(max(dx, p * 8), size.width - p * 8)
            dog(s, p, left: sin(s * 0.55 * 2 * .pi / 2) < 0)
                .position(x: dogX, y: lane(size) - abs(sin(s * 6)) * p * 2)

        case .boneToss:
            // A bone spins up off the top and keeps going, coming back in from the bottom.
            // The dog jumps for it each time it goes by.
            let y = wrap(size.height - CGFloat(s) * size.height * 0.5, span: size.height, margin: 16)
            sprite(Sprites.bone, p).rotationEffect(.degrees(s * 360)).position(x: size.width * 0.86, y: y)
            let jump = y < size.height * 0.2 ? -p * 4 : 0
            dog(s, p, left: true).position(x: size.width * 0.66, y: lane(size) + jump)
                .animation(.easeOut(duration: 0.2), value: jump)

        case .frisbeeLeap:
            // A frisbee sails left to right in waves, the dog leaping after it.
            let x = wrap(CGFloat(s) * size.width * 0.5, span: size.width)
            let fy = lane(size) + CGFloat(sin(s * 3)) * size.height * 0.04
            sprite(Sprites.frisbee, p).rotationEffect(.degrees(sin(s * 3) * 15)).position(x: x, y: fy)
            dog(s, p).position(x: wrap(x - p * 20, span: size.width),
                               y: lane(size) + size.height * 0.05 - abs(sin(s * 3)) * size.height * 0.06)

        case .zoomieLoop:
            // Full zoomies: round and round the edge of the screen.
            let point = edgePoint(CGFloat(s) * 0.22, size)
            dog(s, p, left: point.left)
                .rotationEffect(.degrees(point.angle))
                .position(x: point.x, y: point.y)
        }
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
