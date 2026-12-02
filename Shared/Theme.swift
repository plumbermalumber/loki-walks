import SwiftUI
#if os(iOS)
import UIKit
#endif

extension Color {
    init(r: Double, g: Double, b: Double) {
        self.init(red: r / 255, green: g / 255, blue: b / 255)
    }

    static let lokiMint = Color(r: 143, g: 227, b: 190)
    static let lokiPeach = Color(r: 255, g: 192, b: 138)
    static let lokiSky = Color(r: 159, g: 203, b: 255)
    static let lokiLilac = Color(r: 210, g: 188, b: 255)
    static let lokiButter = Color(r: 255, g: 229, b: 138)
    static let lokiGold = Color(r: 233, g: 201, b: 135)
    static let lokiCoral = Color(r: 255, g: 154, b: 154)
    static let lokiInk = Color(r: 6, g: 20, b: 13)
}

extension ActivityKind {
    var color: Color {
        switch self {
        case .walk: return .lokiMint
        case .jog: return .lokiPeach
        case .play: return .lokiSky
        case .bathroom: return .lokiLilac
        }
    }
}

extension Badge {
    var color: Color {
        switch self {
        case .firstSteps, .firstMile, .streak3, .scenicRoute, .packLeader, .earthDay, .pupparazzi: return .lokiMint
        case .zoomies, .streak5, .goldenHour, .doubleFeature, .thanksgiving, .halloween: return .lokiPeach
        case .earlyBird, .lunchBreak, .newLeash, .weekendWarrior, .perfectWeek, .birthday: return .lokiButter
        case .tenMiles, .fetchMarathon, .proFetcher, .streak7, .gameOn, .varietyPack, .dogDay: return .lokiSky
        case .nightPatrol, .numberTwo, .multitasker, .scoopTroop, .hydrantHistorian, .clockwork, .dearDiary: return .lokiLilac
        case .fiftyMiles, .hundredMiles, .streak30, .centurion, .perfectMonth, .petDay: return .lokiGold
        case .puppyLove, .christmas: return .lokiCoral
        case .streak100, .streak365: return .lokiButter
        case .sayCheese, .openBook: return .lokiPeach
        case .weighToGo, .scaleModel: return .lokiGold
        case .shotCaller, .boosterClub: return .lokiMint
        }
    }
}

/// Black background with soft, slowly drifting color glows. Holds still when Reduce Motion is on.
/// The look a person picked in Settings → Appearance (iPhone).
enum AppTheme: String, CaseIterable, Identifiable {
    case loki, sunset, ocean, lavender, mono, photo

    static let key = "theme"
    static let calmKey = "a11y.calm"
    static let outlinesKey = "a11y.outlines"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .loki: return "LOKI"
        case .sunset: return "Sunset"
        case .ocean: return "Ocean"
        case .lavender: return "Lavender"
        case .mono: return "Mono"
        case .photo: return "Your photo"
        }
    }

    /// Nil means "use each screen's own colors".
    var colors: [Color]? {
        switch self {
        case .loki, .photo: return nil
        case .sunset: return [.lokiPeach, .lokiCoral, .lokiButter]
        case .ocean: return [.lokiSky, .lokiMint, .lokiLilac]
        case .lavender: return [.lokiLilac, .lokiSky, .lokiCoral]
        case .mono: return [Color(white: 0.75), Color(white: 0.5), Color(white: 0.6)]
        }
    }
}

/// Black background with soft, slowly drifting color glows. Holds still when Reduce Motion is on.
/// On iPhone it follows the chosen theme, including a blurred, darkened photo.
struct GlowBackground: View {
    var colors: [Color] = [.lokiMint, .lokiSky, .lokiLilac]
    var strength: Double = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue
    @AppStorage(AppTheme.calmKey) private var calm = false
    @AppStorage("themeStamp") private var stamp = 0
    @State private var drift = false

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .loki }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let spots: [CGPoint] = [
                CGPoint(x: w * 0.3, y: 0),
                CGPoint(x: w * 0.95, y: geo.size.height * 0.15),
                CGPoint(x: w * 0.05, y: geo.size.height * 0.6)
            ]
            let palette = theme.colors ?? colors
            ZStack {
                Color.black
                #if os(iOS)
                if theme == .photo, let image = BackgroundPhoto.image(stamp: stamp) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .blur(radius: 28)
                        .clipped()
                    // Darken so text always stays readable on any photo.
                    Color.black.opacity(0.5)
                }
                #endif
                if theme != .photo {
                    ForEach(Array(palette.prefix(3).enumerated()), id: \.offset) { index, color in
                        Circle()
                            .fill(RadialGradient(
                                colors: [color.opacity((index == 0 ? 0.45 : 0.3) * strength), .clear],
                                center: .center, startRadius: 0, endRadius: w * 0.6))
                            .frame(width: w * 1.2, height: w * 1.2)
                            .position(spots[index])
                            .offset(x: drift ? 24 : 0, y: drift ? 32 : 0)
                    }
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion, !calm else { return }
            withAnimation(.easeInOut(duration: 18).repeatForever(autoreverses: true)) { drift = true }
        }
    }
}

#if os(iOS)
/// The custom background photo, kept on this iPhone only.
enum BackgroundPhoto {
    private static var cache: (stamp: Int, image: UIImage?)?

    private static var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("background.jpg")
    }

    static func image(stamp: Int) -> UIImage? {
        if let cache, cache.stamp == stamp { return cache.image }
        let image = UIImage(contentsOfFile: url.path)
        cache = (stamp, image)
        return image
    }

    static func save(_ data: Data) {
        try? data.write(to: url, options: .atomic)
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "themeStamp") + 1, forKey: "themeStamp")
    }
}
#endif

/// Frosted dark glass card.
struct GlassCard: ViewModifier {
    var radius: CGFloat = 24
    /// Stronger edges when the person turns on Increase Contrast.
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage(AppTheme.outlinesKey) private var outlines = false

    func body(content: Content) -> some View {
        let strong = contrast == .increased || outlines
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(.white.opacity(strong ? 0.45 : 0.12), lineWidth: strong ? 1.5 : 1))
    }
}

/// Tinted glass pill button, like the watch Start button.
struct TintedButtonStyle: ButtonStyle {
    var tint: Color = .lokiMint
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(tint.opacity(configuration.isPressed ? 0.28 : 0.16), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.4)))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension View {
    func glassCard(radius: CGFloat = 24) -> some View { modifier(GlassCard(radius: radius)) }
}

enum Format {
    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    static func miles(_ meters: Double) -> String {
        String(format: "%.2f", meters / RewardEngine.metersPerMile)
    }

    static func minutes(_ seconds: Double) -> String {
        "\(Int((seconds / 60).rounded())) min"
    }

    /// Just the number, in miles or kilometers.
    static func distanceValue(_ meters: Double, metric: Bool) -> String {
        String(format: "%.2f", metric ? meters / 1000 : meters / RewardEngine.metersPerMile)
    }

    static func distanceUnit(metric: Bool) -> String { metric ? "km" : "mi" }

    /// For example "1.48 mi" or "2.38 km".
    static func distance(_ meters: Double, metric: Bool) -> String {
        "\(distanceValue(meters, metric: metric)) \(distanceUnit(metric: metric))"
    }

    /// "Just now", "12 min ago", "3 hr ago", "Yesterday", "4 days ago".
    static func ago(_ date: Date, now: Date = .now) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return "Just now"
        case ..<3600: return "\(Int(seconds / 60)) min ago"
        case ..<86_400:
            let hours = Int(seconds / 3600), minutes = Int(seconds.truncatingRemainder(dividingBy: 3600) / 60)
            return hours < 6 && minutes >= 10 ? "\(hours) hr \(minutes) min ago" : "\(hours) hr ago"
        default:
            let days = Int(seconds / 86_400)
            return days == 1 ? "Yesterday" : "\(days) days ago"
        }
    }

    static func weight(_ pounds: Double, metric: Bool) -> String {
        metric ? String(format: "%.1f kg", pounds * 0.453592) : String(format: "%.0f lb", pounds)
    }
}

/// Where the units choice is stored on the iPhone.
enum Units {
    static let key = "useMetric"
}

enum Quips {
    static func done(_ kind: ActivityKind) -> String {
        switch kind {
        case .walk: return ["Good walk. Tail status: wagging.", "Every tree has been informed.", "Walk complete. Nap pending."].randomElement()!
        case .jog: return ["Zoomies, logged.", "Faster than the mail carrier. Probably.", "Jog done. Water bowl, stat."].randomElement()!
        case .play: return ["Ball retired. For now.", "Fun had. Officially.", "Play logged. Chaos contained."].randomElement()!
        case .bathroom: return "Business logged."
        }
    }

    static func bathroom(_ type: BathroomType) -> String {
        type == .pee ? "Pee logged. Hydrant secured." : "Poop logged. Good dog."
    }

    static func progress(minutes: Int, goal: Int) -> String {
        if minutes >= goal { return "Goal crushed. Nap earned." }
        if minutes == 0 { return "Fresh day. Leash is by the door." }
        return "\(goal - minutes) min to go. The leash believes in you."
    }
}
