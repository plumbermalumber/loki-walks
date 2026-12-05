import SwiftUI

/// The look of a new reward, on the watch and the iPhone, so it never looks like the summary:
/// slow turning rays of light behind the badge and a few twinkling sparkles.
/// Holds still with Reduce Motion.
struct RewardBurst: View {
    let tint: Color
    var rays = 14

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let side = max(geo.size.width, geo.size.height) * 1.5
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
                let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
                ZStack {
                    RadialGradient(colors: [tint.opacity(0.55), tint.opacity(0.12), .clear],
                                   center: .center, startRadius: 0, endRadius: side * 0.4)
                    ZStack {
                        ForEach(0..<rays, id: \.self) { i in
                            Ray()
                                .fill(LinearGradient(colors: [tint.opacity(0.45), tint.opacity(0)],
                                                     startPoint: .bottom, endPoint: .top))
                                .frame(width: side * 0.16, height: side / 2)
                                .offset(y: -side / 4)
                                .rotationEffect(.degrees(Double(i) / Double(rays) * 360))
                        }
                    }
                    .rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 30) * 12))
                    ForEach(0..<8, id: \.self) { i in
                        let angle = CGFloat(i) * 0.785 + 0.4
                        let reach = min(geo.size.width, geo.size.height) * (0.34 + 0.08 * CGFloat(i % 3))
                        let twinkle = 0.5 + 0.5 * sin(t * 3 + Double(i) * 1.7)
                        Image(systemName: "sparkle")
                            .font(.system(size: 8 + CGFloat(i % 3) * 4, weight: .bold))
                            .foregroundStyle(.white)
                            .opacity(reduceMotion ? 0.7 : twinkle)
                            .scaleEffect(reduceMotion ? 1 : 0.6 + 0.4 * twinkle)
                            .offset(x: cos(angle) * reach, y: sin(angle) * reach)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A thin wedge of light, wide at the outside.
    private struct Ray: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.midX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.closeSubpath()
            return p
        }
    }
}

/// "NEW BADGE" in a small capsule, above the reward's title.
struct NewBadgeTag: View {
    let tint: Color
    var compact = false

    var body: some View {
        Text("NEW BADGE")
            .font(.system(compact ? .caption2 : .caption, design: .rounded).weight(.heavy))
            .tracking(1.5)
            .foregroundStyle(.black)
            .padding(.horizontal, compact ? 8 : 12)
            .padding(.vertical, compact ? 3 : 5)
            .background(tint, in: Capsule())
    }
}
