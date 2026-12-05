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
    static let elephantA = [
        "......EEEE......",
        "....EEEEEEEE....",
        "..EEEEEEEEEEEE..",
        ".EEEEEEEEEEEDEE.",
        ".EEEEEEEEEEEEEEE",
        ".EEEEEEEEEEEWE.E",
        "EEEEEEEEEEEE...E",
        ".EEEEEEEEEEE...E",
        "..EE.EE..EE.EE..",
        "..EE.EE..EE.EE..",
    ]
    static let elephantB = [
        "......EEEE......",
        "....EEEEEEEE....",
        "..EEEEEEEEEEEE..",
        ".EEEEEEEEEEEDEE.",
        ".EEEEEEEEEEEEEEE",
        ".EEEEEEEEEEEWEE.",
        "EEEEEEEEEEEE..E.",
        ".EEEEEEEEEEE..E.",
        "...EE.EE.EE..EE.",
        "..EE...EE.EE..EE",
    ]
    static let catA = [
        "..........C.C",
        "..........CCC",
        "C........CCDC",
        ".C.......CCC.",
        "..CCCCCCCCC..",
        "..CCCCCCCC...",
        "..C.C...C.C..",
        ".C...C.C...C.",
    ]
    static let catB = [
        "..........C.C",
        "..........CCC",
        ".........CCDC",
        "CC.......CCC.",
        "..CCCCCCCCC..",
        "..CCCCCCCC...",
        "...CC...CC...",
        "...C.C..C.C..",
    ]
    static let duckA = [
        "....YYY..",
        "....YDYOO",
        ".....YY..",
        "Y..YYYY..",
        "YYYYYYYY.",
        ".YYYYYY..",
        "..O..O...",
    ]
    static let duckB = [
        "....YYY..",
        "....YDYOO",
        ".....YY..",
        "Y..YYYY..",
        "YYYYYYYY.",
        ".YYYYYY..",
        "...O.O...",
    ]
    static let dinoA = [
        "........NNNNN.",
        ".......NNDNNNN",
        ".......NNNNNNN",
        ".......NNNNN..",
        "N.....NNNN....",
        "NN...NNNNNN...",
        ".NNNNNNNN.N...",
        "..NNNNNNN.....",
        "...NNNNN......",
        "...NN.NN......",
        "...N...N......",
    ]
    static let dinoB = [
        "........NNNNN.",
        ".......NNDNNNN",
        ".......NNNNNNN",
        ".......NNNNN..",
        "N.....NNNN....",
        "NN...NNNNNN...",
        ".NNNNNNNN.N...",
        "..NNNNNNN.....",
        "...NNNNN......",
        "....NNN.......",
        "...N..N.......",
    ]
    static let beeA = [
        "..WW...",
        "..WW...",
        ".YKYKY.",
        "YYKYKYD",
        ".YKYKY.",
    ]
    static let beeB = [
        ".......",
        ".WWW...",
        ".YKYKY.",
        "YYKYKYD",
        ".YKYKY.",
    ]
    static let chickenA = [
        "....RR..",
        "...WWW..",
        "...WDWO.",
        "W..WWW..",
        "WWWWWW..",
        ".WWWWW..",
        "..WWW...",
        "..O.O...",
    ]
    static let chickenB = [
        "....RR..",
        "...WWW..",
        "...WDWO.",
        "W..WWW..",
        "WWWWWW..",
        ".WWWWW..",
        "..WWW...",
        "...OO...",
    ]
}

/// A little 8-bit show after a walk, on the watch (whole screen) and the iPhone (in the top card). Characters bounce off the
/// edges (poking past them a little as they turn) and run back through the middle. They keep moving all over the screen, so nothing parks on the words.
struct ScreenRomp: View {
    enum Style: CaseIterable {
        case squirrelChase, ballChase, runBuddies, petHearts, laserTag, boneToss, frisbeeLeap, zoomieLoop
        case elephantChase, catChase, duckParade, dinoStomp, beeBuzz, chickenScatter, rainbowPack

        var name: String {
            switch self {
            case .squirrelChase: return "A dog chasing a squirrel around the screen"
            case .ballChase: return "A dog chasing a bouncing ball"
            case .runBuddies: return "A person running with their dog"
            case .petHearts: return "A dog getting pets, with little hearts floating up"
            case .laserTag: return "A dog chasing a laser dot"
            case .boneToss: return "A dog leaping after a spinning bone"
            case .frisbeeLeap: return "A dog leaping for a frisbee"
            case .elephantChase:
            // Run! An elephant stomps after the dog, ears and all.
            let dogAt = roam(s, size, speed: 0.36)
            let ellie = roam(s, size, speed: 0.36, delay: 0.75)
            dog(s, p, left: headingLeft(s, size, speed: 0.36)).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 8)) * p * 2)
            sprite(frame(s, 5) ? Sprites.elephantA : Sprites.elephantB, p, left: headingLeft(s, size, speed: 0.36, delay: 0.75))
                .position(x: ellie.x, y: ellie.y - abs(sin(s * 5)) * p)

        case .catChase:
            // Role reversal: the cat is in charge today.
            let dogAt = roam(s, size, speed: 0.4)
            let cat = roam(s, size, speed: 0.4, delay: 0.45)
            dog(s, p, left: headingLeft(s, size, speed: 0.4)).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 7)) * p * 2)
            sprite(frame(s, 9) ? Sprites.catA : Sprites.catB, p, left: headingLeft(s, size, speed: 0.4, delay: 0.45))
                .position(x: cat.x, y: cat.y - abs(sin(s * 6)) * p * 2)

        case .duckParade:
            // Mama duck, three ducklings, and a very polite dog at the back.
            let speed: CGFloat = 0.2
            let mama = roam(s, size, speed: speed)
            sprite(frame(s, 4) ? Sprites.duckA : Sprites.duckB, p, left: headingLeft(s, size, speed: speed)).position(mama)
            ForEach(1..<4, id: \.self) { i in
                let d = Double(i) * 0.32
                let chick = roam(s, size, speed: speed, delay: d)
                sprite(frame(s + d, 6) ? Sprites.duckA : Sprites.duckB, p * 0.6, left: headingLeft(s, size, speed: speed, delay: d))
                    .position(x: chick.x, y: chick.y + p * 1.5)
            }
            let dogAt = roam(s, size, speed: speed, delay: 1.6)
            dog(s * 0.6, p, left: headingLeft(s, size, speed: speed, delay: 1.6)).position(dogAt)

        case .dinoStomp:
            // A dinosaur, for some reason. The dog is faster.
            let dogAt = roam(s, size, speed: 0.38)
            let dino = roam(s, size, speed: 0.38, delay: 0.8)
            dog(s, p, left: headingLeft(s, size, speed: 0.38)).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 8)) * p * 2)
            sprite(frame(s, 4) ? Sprites.dinoA : Sprites.dinoB, p, left: headingLeft(s, size, speed: 0.38, delay: 0.8))
                .position(x: dino.x, y: dino.y - abs(sin(s * 4)) * p * 1.5)

        case .beeBuzz:
            // A bee loops circles around the dog, who would like it to stop.
            let dogAt = roam(s, size, speed: 0.3)
            let orbit = p * 14
            dog(s, p, left: headingLeft(s, size, speed: 0.3)).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 9)) * p * 2)
            sprite(frame(s, 14) ? Sprites.beeA : Sprites.beeB, p, left: sin(s * 4) > 0)
                .position(x: dogAt.x + CGFloat(cos(s * 4)) * orbit, y: dogAt.y - p * 6 + CGFloat(sin(s * 4)) * orbit * 0.6)

        case .chickenScatter:
            // Chickens everywhere, each going its own way, the dog trying to keep up with one.
            ForEach(0..<3, id: \.self) { i in
                let speed = 0.28 + 0.07 * CGFloat(i)
                let hen = roam(s + Double(i) * 1.3, size, speed: speed)
                sprite(frame(s + Double(i), 7) ? Sprites.chickenA : Sprites.chickenB, p,
                       left: headingLeft(s + Double(i) * 1.3, size, speed: speed))
                    .position(x: hen.x, y: hen.y - abs(sin(s * 7 + Double(i))) * p * 2)
            }
            let dogAt = roam(s + 1.3, size, speed: 0.35, delay: 0.5)
            dog(s, p, left: headingLeft(s + 1.3, size, speed: 0.35, delay: 0.5)).position(dogAt)

        case .rainbowPack:
            // Four dogs, four colors (or all one color but one), all with zoomies.
            ForEach(0..<packPalettes.count, id: \.self) { i in
                let d = Double(i) * 0.35
                let at = roam(s, size, speed: 0.34, delay: d)
                PixelSprite(rows: frame(s + d) ? Sprites.dogA : Sprites.dogB, pixel: p, palette: packPalettes[i],
                            flipped: headingLeft(s, size, speed: 0.34, delay: d))
                    .position(x: at.x, y: at.y - abs(sin(s * 7 + Double(i))) * p * 2)
            }

        case .zoomieLoop: return "A dog doing zoomies in big loops"
            case .elephantChase: return "A dog running from an elephant"
            case .catChase: return "A cat chasing a dog, for once"
            case .duckParade: return "A duck and her ducklings, with a dog politely following"
            case .dinoStomp: return "A dog outrunning a dinosaur"
            case .beeBuzz: return "A bee buzzing circles around a dog"
            case .chickenScatter: return "A dog chasing a flock of chickens"
            case .rainbowPack: return "A pack of colorful dogs doing zoomies"
            }
        }
    }

    let style: Style
    let tint: Color
    var animating = true
    /// Picked once per show (kept in State, so a redraw never changes the colors).
    @State private var palette: [Character: Color]
    /// One palette per dog in the pack: all different, or all the same but one.
    @State private var packPalettes: [[Character: Color]]
    @State private var start = Date()

    /// Bright 8-bit colors for the dogs.
    static let brights: [Color] = [
        .lokiMint, .lokiSky, .lokiLilac, .lokiButter, .lokiCoral, .orange, .pink,
        Color(red: 0.45, green: 0.95, blue: 0.55), Color(red: 0.4, green: 0.6, blue: 1.0)
    ]

    init(style: Style, tint: Color, animating: Bool = true) {
        self.style = style
        self.tint = tint
        self.animating = animating
        // Half the time the dog matches the activity's color, half the time it's a surprise.
        let dogColor = Bool.random() ? tint : (Self.brights.randomElement() ?? tint)
        let base: [Character: Color] = [
            "X": dogColor, "D": .black, "O": .orange, "B": Color(red: 0.55, green: 0.33, blue: 0.18),
            "S": .white, "Y": .lokiButter, "G": .white, "R": .lokiCoral, "W": .white, "P": .lokiLilac,
            "E": Color(white: 0.66), "C": [Color.orange, Color(white: 0.75), .lokiLilac].randomElement() ?? .orange,
            "N": Color(red: 0.35, green: 0.85, blue: 0.4), "K": Color(white: 0.12)
        ]
        _palette = State(initialValue: base)
        let colors: [Color]
        if Bool.random() {
            colors = Array(Self.brights.shuffled().prefix(4))
        } else {
            let same = tint
            let odd = Self.brights.filter { $0 != same }.randomElement() ?? .lokiCoral
            var four = [same, same, same, same]
            four[Int.random(in: 0..<4)] = odd
            colors = four
        }
        _packPalettes = State(initialValue: colors.map { color in base.merging(["X": color]) { _, new in new } })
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

    /// A path that wanders all over the screen, through the middle too, bouncing off the edges.
    /// Things can poke a little past an edge as they turn, but never stay off screen.
    /// `delay` puts a chaser a little behind on the same path.
    private func roam(_ s: Double, _ size: CGSize, speed: CGFloat = 0.32, delay: Double = 0) -> CGPoint {
        let t = CGFloat(max(0, s - delay))
        let v = size.width * speed
        let pad: CGFloat = 6
        let x = bounceCoord(t * abs(CGFloat(cos(heading))) * v + size.width * 0.37, size.width - pad * 2) + pad
        let y = bounceCoord(t * abs(CGFloat(sin(heading))) * v * 0.9 + size.height * 0.61, size.height - pad * 2) + pad
        return CGPoint(x: x, y: y)
    }

    /// Which way it's heading right now, so sprites face where they're going.
    private func headingLeft(_ s: Double, _ size: CGSize, speed: CGFloat = 0.32, delay: Double = 0) -> Bool {
        roam(s + 0.05, size, speed: speed, delay: delay).x < roam(s, size, speed: speed, delay: delay).x
    }

    // MARK: Scenes

    @ViewBuilder
    private func scene(_ s: Double, _ size: CGSize) -> some View {
        let p = pixel(size)
        switch style {
        case .squirrelChase:
            // The squirrel leads, the dog right behind, all over the screen.
            let squirrel = roam(s, size, speed: 0.38)
            let dogAt = roam(s, size, speed: 0.38, delay: 0.5)
            sprite(frame(s, 10) ? Sprites.squirrelA : Sprites.squirrelB, p, left: headingLeft(s, size, speed: 0.38))
                .position(x: squirrel.x, y: squirrel.y - abs(sin(s * 7)) * p * 3)
            dog(s, p, left: headingLeft(s, size, speed: 0.38, delay: 0.5))
                .position(x: dogAt.x, y: dogAt.y - abs(sin(s * 6)) * p * 2)

        case .ballChase:
            // A ball bounces along, the dog chasing it.
            let ball = roam(s, size, speed: 0.4)
            let dogAt = roam(s, size, speed: 0.4, delay: 0.55)
            sprite(Sprites.ball, p).position(x: ball.x, y: ball.y - abs(sin(s * 5)) * p * 7)
            dog(s, p, left: headingLeft(s, size, speed: 0.4, delay: 0.55)).position(dogAt)

        case .runBuddies:
            // A person and their dog jogging together, the dog a step ahead.
            let runner = roam(s, size, speed: 0.26)
            let dogAt = roam(s, size, speed: 0.26, delay: -0.35)
            person(s, p, left: headingLeft(s, size, speed: 0.26)).position(runner)
            dog(s, p, left: headingLeft(s, size, speed: 0.26, delay: -0.35)).position(x: dogAt.x, y: dogAt.y + p * 2)

        case .petHearts:
            // A slow stroll with pets along the way. Hearts float up off the top and back in from the bottom.
            let walker = roam(s, size, speed: 0.12)
            let left = headingLeft(s, size, speed: 0.12)
            sprite(Sprites.personB, p, left: left).position(walker)
            sprite(Sprites.dogSit, p, left: left)
                .position(x: walker.x + (left ? -p * 11 : p * 11), y: walker.y + p * 2 + CGFloat(sin(s * 6)) * p * 0.4)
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
            // A spinning bone bounces all over the screen, the dog leaping after it.
            let bone = roam(s, size, speed: 0.45)
            let dogAt = roam(s, size, speed: 0.45, delay: 0.5)
            sprite(Sprites.bone, p).rotationEffect(.degrees(s * 360)).position(bone)
            dog(s, p, left: headingLeft(s, size, speed: 0.45, delay: 0.5)).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 4)) * p * 5)

        case .frisbeeLeap:
            // A frisbee sails in waves, the dog leaping after it.
            let disc = roam(s, size, speed: 0.42)
            let dogAt = roam(s, size, speed: 0.42, delay: 0.5)
            sprite(Sprites.frisbee, p).rotationEffect(.degrees(sin(s * 3) * 15))
                .position(x: disc.x, y: disc.y + CGFloat(sin(s * 3)) * p * 5)
            dog(s, p, left: headingLeft(s, size, speed: 0.42, delay: 0.5)).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 3)) * p * 6)

        case .elephantChase:
            // Run! An elephant stomps after the dog, ears and all.
            let dogAt = roam(s, size, speed: 0.36)
            let ellie = roam(s, size, speed: 0.36, delay: 0.75)
            dog(s, p, left: headingLeft(s, size, speed: 0.36)).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 8)) * p * 2)
            sprite(frame(s, 5) ? Sprites.elephantA : Sprites.elephantB, p, left: headingLeft(s, size, speed: 0.36, delay: 0.75))
                .position(x: ellie.x, y: ellie.y - abs(sin(s * 5)) * p)

        case .catChase:
            // Role reversal: the cat is in charge today.
            let dogAt = roam(s, size, speed: 0.4)
            let cat = roam(s, size, speed: 0.4, delay: 0.45)
            dog(s, p, left: headingLeft(s, size, speed: 0.4)).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 7)) * p * 2)
            sprite(frame(s, 9) ? Sprites.catA : Sprites.catB, p, left: headingLeft(s, size, speed: 0.4, delay: 0.45))
                .position(x: cat.x, y: cat.y - abs(sin(s * 6)) * p * 2)

        case .duckParade:
            // Mama duck, three ducklings, and a very polite dog at the back.
            let speed: CGFloat = 0.2
            let mama = roam(s, size, speed: speed)
            sprite(frame(s, 4) ? Sprites.duckA : Sprites.duckB, p, left: headingLeft(s, size, speed: speed)).position(mama)
            ForEach(1..<4, id: \.self) { i in
                let d = Double(i) * 0.32
                let chick = roam(s, size, speed: speed, delay: d)
                sprite(frame(s + d, 6) ? Sprites.duckA : Sprites.duckB, p * 0.6, left: headingLeft(s, size, speed: speed, delay: d))
                    .position(x: chick.x, y: chick.y + p * 1.5)
            }
            let dogAt = roam(s, size, speed: speed, delay: 1.6)
            dog(s * 0.6, p, left: headingLeft(s, size, speed: speed, delay: 1.6)).position(dogAt)

        case .dinoStomp:
            // A dinosaur, for some reason. The dog is faster.
            let dogAt = roam(s, size, speed: 0.38)
            let dino = roam(s, size, speed: 0.38, delay: 0.8)
            dog(s, p, left: headingLeft(s, size, speed: 0.38)).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 8)) * p * 2)
            sprite(frame(s, 4) ? Sprites.dinoA : Sprites.dinoB, p, left: headingLeft(s, size, speed: 0.38, delay: 0.8))
                .position(x: dino.x, y: dino.y - abs(sin(s * 4)) * p * 1.5)

        case .beeBuzz:
            // A bee loops circles around the dog, who would like it to stop.
            let dogAt = roam(s, size, speed: 0.3)
            let orbit = p * 14
            dog(s, p, left: headingLeft(s, size, speed: 0.3)).position(x: dogAt.x, y: dogAt.y - abs(sin(s * 9)) * p * 2)
            sprite(frame(s, 14) ? Sprites.beeA : Sprites.beeB, p, left: sin(s * 4) > 0)
                .position(x: dogAt.x + CGFloat(cos(s * 4)) * orbit, y: dogAt.y - p * 6 + CGFloat(sin(s * 4)) * orbit * 0.6)

        case .chickenScatter:
            // Chickens everywhere, each going its own way, the dog trying to keep up with one.
            ForEach(0..<3, id: \.self) { i in
                let speed = 0.28 + 0.07 * CGFloat(i)
                let hen = roam(s + Double(i) * 1.3, size, speed: speed)
                sprite(frame(s + Double(i), 7) ? Sprites.chickenA : Sprites.chickenB, p,
                       left: headingLeft(s + Double(i) * 1.3, size, speed: speed))
                    .position(x: hen.x, y: hen.y - abs(sin(s * 7 + Double(i))) * p * 2)
            }
            let dogAt = roam(s + 1.3, size, speed: 0.35, delay: 0.5)
            dog(s, p, left: headingLeft(s + 1.3, size, speed: 0.35, delay: 0.5)).position(dogAt)

        case .rainbowPack:
            // Four dogs, four colors (or all one color but one), all with zoomies.
            ForEach(0..<packPalettes.count, id: \.self) { i in
                let d = Double(i) * 0.35
                let at = roam(s, size, speed: 0.34, delay: d)
                PixelSprite(rows: frame(s + d) ? Sprites.dogA : Sprites.dogB, pixel: p, palette: packPalettes[i],
                            flipped: headingLeft(s, size, speed: 0.34, delay: d))
                    .position(x: at.x, y: at.y - abs(sin(s * 7 + Double(i))) * p * 2)
            }

        case .zoomieLoop:
            // Full zoomies: big figure eights through the middle of the screen.
            let a = s * 1.6
            dog(s, p, left: cos(a) < 0)
                .rotationEffect(.degrees(cos(a * 2) * 18))
                .position(x: size.width * 0.5 + CGFloat(sin(a)) * size.width * 0.38,
                          y: size.height * 0.5 + CGFloat(sin(a * 2)) * size.height * 0.3)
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

}
