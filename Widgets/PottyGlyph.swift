import SwiftUI

/// The pee drop or LOKI's own poop icon, the same ones the app uses everywhere
/// (never the emoji), for the widgets, lock screen and Dynamic Island.
struct PottyGlyph: View {
    /// "pee" or "poop". Any SF Symbol name works too.
    let symbol: String
    var size: CGFloat = 13
    var color: Color = .white

    var body: some View {
        if symbol == "poop" {
            WidgetPoopShape()
                .fill(color)
                .frame(width: size * 1.1, height: size)
        } else {
            Image(systemName: symbol == "pee" ? "drop.fill" : symbol)
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(color)
        }
    }
}

/// A copy of the app's PoopShape (Shared isn't part of the widgets).
/// A soft three-tier swirl with a little curl on top.
struct WidgetPoopShape: Shape {
    func path(in r: CGRect) -> Path {
        func box(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> CGRect {
            CGRect(x: r.minX + r.width * x0, y: r.minY + r.height * y0,
                   width: r.width * (x1 - x0), height: r.height * (y1 - y0))
        }
        var p = Path()
        p.addRoundedRect(in: box(0.02, 0.66, 0.98, 1.0), cornerSize: CGSize(width: r.width * 0.2, height: r.height * 0.17))
        p.addRoundedRect(in: box(0.14, 0.40, 0.86, 0.74), cornerSize: CGSize(width: r.width * 0.18, height: r.height * 0.17))
        p.addRoundedRect(in: box(0.28, 0.16, 0.72, 0.46), cornerSize: CGSize(width: r.width * 0.15, height: r.height * 0.15))
        p.move(to: CGPoint(x: r.minX + r.width * 0.44, y: r.minY + r.height * 0.2))
        p.addQuadCurve(to: CGPoint(x: r.minX + r.width * 0.62, y: r.minY),
                       control: CGPoint(x: r.minX + r.width * 0.38, y: r.minY + r.height * 0.02))
        p.addQuadCurve(to: CGPoint(x: r.minX + r.width * 0.6, y: r.minY + r.height * 0.2),
                       control: CGPoint(x: r.minX + r.width * 0.56, y: r.minY + r.height * 0.1))
        p.closeSubpath()
        return p
    }
}
