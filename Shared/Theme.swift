import SwiftUI
import UIKit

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
        default:
            // Daily challenge badges take turns through the palette, so the section looks varied.
            let palette: [Color] = [.lokiLilac, .lokiSky, .lokiMint, .lokiPeach, .lokiButter, .lokiGold, .lokiCoral]
            let index = Badge.allCases.firstIndex(of: self) ?? 0
            return palette[index % palette.count]
        }
    }
}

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

    /// Nil means the LOKI colors (see palette).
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

extension AppTheme {
    /// The one accent color for the chosen theme. The watch uses it on every screen,
    /// so Walk, Jog and Play look the same instead of each having its own color.
    var accent: Color {
        switch self {
        case .loki, .photo: return .lokiMint
        case .sunset: return .lokiPeach
        case .ocean: return .lokiSky
        case .lavender: return .lokiLilac
        case .mono: return Color(white: 0.85)
        }
    }

    /// The glow colors for every screen. On the iPhone the LOKI and photo themes use one set
    /// everywhere too, so moving between pages never changes the colors. (The watch keeps each
    /// screen's single accent glow, which already matches across pages.)
    func palette(fallback: [Color]) -> [Color] {
        if let colors { return colors }
        #if os(iOS)
        return [.lokiMint, .lokiSky, .lokiLilac]
        #else
        return fallback
        #endif
    }

    /// The accent for whatever theme is picked right now.
    static var currentAccent: Color {
        (AppTheme(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .loki).accent
    }
}

/// The screens on the watch, in the order set on the iPhone (Settings, Apple Watch screens).
enum WatchScreen: String, CaseIterable, Identifiable, Codable {
    case walk, play, jog, mood, bathroom

    static let key = "watch.order"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .walk: return ActivityKind.walk.title
        case .play: return ActivityKind.play.title
        case .jog: return ActivityKind.jog.title
        case .mood: return "Mood"
        case .bathroom: return ActivityKind.bathroom.title
        }
    }

    var symbol: String {
        switch self {
        case .walk: return ActivityKind.walk.symbol
        case .play: return ActivityKind.play.symbol
        case .jog: return ActivityKind.jog.symbol
        case .mood: return "face.smiling.inverse"
        case .bathroom: return ActivityKind.bathroom.symbol
        }
    }

    /// Pee & Poop goes last unless moved.
    static let standard: [WatchScreen] = [.walk, .play, .jog, .mood, .bathroom]

    /// The saved order, with any missing screen added at the end, so nothing ever disappears.
    static func order(_ raw: [String]? = nil) -> [WatchScreen] {
        let saved = (raw ?? UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(WatchScreen.init(rawValue:))
        var seen = Set<WatchScreen>()
        var result = saved.filter { seen.insert($0).inserted }
        result += standard.filter { !seen.contains($0) }
        return result
    }

    static func save(_ order: [WatchScreen]) {
        UserDefaults.standard.set(order.map(\.rawValue), forKey: key)
    }
}

/// The small popup after a log, like "Pee logged". Short, in the same rounded, heavy type as
/// the rest of LOKI, on frosted glass with a thin edge in the theme color.
struct ToastLabel: View {
    let text: String
    var compact = false

    var body: some View {
        Text(text)
            .font(.system(compact ? .footnote : .subheadline, design: .rounded).weight(.heavy))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, compact ? 12 : 18)
            .padding(.vertical, compact ? 7 : 11)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(AppTheme.currentAccent.opacity(0.55)))
    }
}

/// Black background with soft color glows that drift slowly on the iPhone. Holds still with Reduce
/// Motion, Calm, Low Power Mode, and always on the watch.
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
            let palette = theme.palette(fallback: colors)
            // The photo, if that's the theme and it's here (the watch's copy can take a moment to arrive).
            let photo = theme == .photo ? BackgroundPhoto.image(stamp: stamp) : nil
            ZStack {
                Color.black
                if let image = photo {
                    // Your photo, clearly visible: only a whisper of softening.
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .blur(radius: 1.5, opaque: true)
                    // Darker toward the bottom, where most of the text sits, so it stays readable.
                    LinearGradient(colors: [.black.opacity(0.2), .black.opacity(0.35), .black.opacity(0.55)],
                                   startPoint: .top, endPoint: .bottom)
                }
                if photo == nil {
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
            // The drift is a nicety, so it gives way to battery: never on the watch (its screens are
            // brief and its battery small), and not on the iPhone in Low Power Mode.
            #if os(watchOS)
            return
            #else
            guard !reduceMotion, !calm, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
            withAnimation(.easeInOut(duration: 18).repeatForever(autoreverses: true)) { drift = true }
            #endif
        }
    }
}

/// The custom background photo. Kept on the iPhone, with a smaller copy sent to the watch.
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

    /// Where the saved photo lives, for sending a copy to the watch.
    static var fileURL: URL { url }
}

/// The Appearance switch for Apple's Liquid Glass (iOS 26 and later).
/// When it's on, cards, buttons and sliders become real glass that bends the colors behind
/// it and reacts to touch. When it's off, or on older systems, they use frosted material.
enum LiquidGlass {
    static let key = "appearance.liquidGlass"

    /// True on systems that have Liquid Glass.
    static var supported: Bool {
        if #available(iOS 26.0, watchOS 26.0, *) { return true }
        return false
    }

    /// On by default on the watch, where it's the whole look. Off by default on the iPhone (Appearance).
    static var defaultOn: Bool {
        #if os(watchOS)
        return true
        #else
        return false
        #endif
    }

    /// Switched on and available here.
    static var isOn: Bool { supported && (UserDefaults.standard.object(forKey: key) as? Bool ?? defaultOn) }
}

/// Frosted dark glass card, or real Liquid Glass when that's switched on.
struct GlassCard: ViewModifier {
    var radius: CGFloat = 24
    /// Stronger edges when the person turns on Increase Contrast.
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage(AppTheme.outlinesKey) private var outlines = false
    @AppStorage(LiquidGlass.key) private var liquid = LiquidGlass.defaultOn

    func body(content: Content) -> some View {
        let strong = contrast == .increased || outlines
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            if liquid && LiquidGlass.supported {
                if #available(iOS 26.0, watchOS 26.0, *) {
                    content.glassEffect(.regular, in: shape)
                }
            } else {
                content.background(.ultraThinMaterial, in: shape)
            }
        }
        .overlay(shape.strokeBorder(.white.opacity(strong ? 0.45 : (liquid ? 0.06 : 0.12)), lineWidth: strong ? 1.5 : 1))
    }
}

/// Tinted glass pill button, like the watch Start button.
struct TintedButtonStyle: ButtonStyle {
    var tint: Color = .lokiMint
    var height: CGFloat = 48
    @AppStorage(LiquidGlass.key) private var liquid = LiquidGlass.defaultOn

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .font(.headline)
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: height)
        return Group {
            if liquid && LiquidGlass.supported {
                if #available(iOS 26.0, watchOS 26.0, *) {
                    // Tinted glass that wobbles and glows under your finger.
                    label.glassEffect(.regular.tint(tint.opacity(0.25)).interactive(), in: Capsule())
                }
            } else {
                label
                    .background(tint.opacity(configuration.isPressed ? 0.28 : 0.16), in: Capsule())
                    .overlay(Capsule().strokeBorder(tint.opacity(0.4)))
            }
        }
        .scaleEffect(configuration.isPressed ? 0.97 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// A row of choices with a glass thumb you can tap, or hold and slide across.
struct GlassSegmented<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    var tint: Color = .lokiMint

    @AppStorage(LiquidGlass.key) private var liquid = LiquidGlass.defaultOn
    @Namespace private var thumb
    @State private var width: CGFloat = 1
    @State private var dragging = false
    /// Which way the current drag is going, decided at its start.
    @State private var sideways: Bool?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let on = option == selection
                Text(title(option))
                    .font(.subheadline.weight(on ? .bold : .semibold))
                    .foregroundStyle(on ? Color.primary : Color.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background {
                        if on { thumbView.matchedGeometryEffect(id: "thumb", in: thumb) }
                    }
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(title(option))
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { select(option) }
            }
        }
        .padding(3)
        .background(Color.white.opacity(0.06), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.1)))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max(1, $0) }
        // A tap picks. A sideways drag slides the thumb. An up or down drag is a scroll of the
        // page, so it's left alone (it used to flip the switch on the way past).
        .onTapGesture(coordinateSpace: .local) { location in pick(at: location.x) }
        .simultaneousGesture(
            DragGesture(minimumDistance: 10)
                .onChanged { value in
                    if sideways == nil {
                        sideways = abs(value.translation.width) > abs(value.translation.height)
                    }
                    guard sideways == true else { return }
                    if !dragging { withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { dragging = true } }
                    pick(at: value.location.x)
                }
                .onEnded { value in
                    if sideways == true { pick(at: value.location.x) }
                    sideways = nil
                    if dragging { withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { dragging = false } }
                }
        )
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var thumbView: some View {
        if liquid && LiquidGlass.supported {
            if #available(iOS 26.0, watchOS 26.0, *) {
                Capsule().fill(tint.opacity(0.12))
                    .glassEffect(.regular.tint(tint.opacity(0.2)).interactive(), in: Capsule())
                    .scaleEffect(dragging ? 1.12 : 1)
            }
        } else {
            Capsule().fill(tint.opacity(dragging ? 0.3 : 0.22))
                .overlay(Capsule().strokeBorder(tint.opacity(0.5)))
                .scaleEffect(dragging ? 1.06 : 1)
        }
    }

    private func pick(at x: CGFloat) {
        guard !options.isEmpty else { return }
        let index = min(options.count - 1, max(0, Int(x / (width / CGFloat(options.count)))))
        select(options[index])
    }

    private func select(_ option: Value) {
        guard option != selection else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) { selection = option }
    }
}

/// A round floating button: real Liquid Glass when that's on, frosted glass otherwise.
struct GlassCircle<S: ShapeStyle>: ViewModifier {
    let tint: Color
    let fallback: S
    var strength: Double = 0.3
    @AppStorage(LiquidGlass.key) private var liquid = LiquidGlass.defaultOn

    func body(content: Content) -> some View {
        if liquid && LiquidGlass.supported {
            if #available(iOS 26.0, watchOS 26.0, *) {
                content.glassEffect(.regular.tint(tint.opacity(strength)).interactive(), in: Circle())
            } else {
                content.background(fallback, in: Circle())
            }
        } else {
            content.background(fallback, in: Circle())
        }
    }
}

struct GlassOrb: ViewModifier {
    var tint: Color = .lokiMint
    @AppStorage(LiquidGlass.key) private var liquid = LiquidGlass.defaultOn

    func body(content: Content) -> some View {
        if liquid && LiquidGlass.supported {
            if #available(iOS 26.0, watchOS 26.0, *) {
                content.glassEffect(.regular.tint(tint.opacity(0.25)).interactive(), in: Circle())
            } else {
                content
            }
        } else {
            content
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(tint.opacity(0.45), lineWidth: 1))
                .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
        }
    }
}

/// A pill-shaped button background: real Liquid Glass when that's on, frosted otherwise.
struct GlassChip: ViewModifier {
    @AppStorage(LiquidGlass.key) private var liquid = LiquidGlass.defaultOn

    func body(content: Content) -> some View {
        if liquid && LiquidGlass.supported {
            if #available(iOS 26.0, watchOS 26.0, *) {
                content.glassEffect(.regular.interactive(), in: Capsule())
            } else {
                content
            }
        } else {
            content
                .background(Color.white.opacity(0.08), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
        }
    }
}

#if os(iOS)
/// The background of a settings-style list row: Liquid Glass when that's on, LOKI's frosted glass otherwise.
struct GlassRowBackground: View {
    @AppStorage(LiquidGlass.key) private var liquid = LiquidGlass.defaultOn

    var body: some View {
        if liquid && LiquidGlass.supported {
            if #available(iOS 26.0, *) {
                Rectangle().fill(Color.white.opacity(0.02)).glassEffect(.regular, in: Rectangle())
            } else {
                Rectangle().fill(.ultraThinMaterial)
            }
        } else {
            Rectangle().fill(.ultraThinMaterial)
        }
    }
}
#endif

extension View {
    #if os(iOS)
    /// Puts every row of a list section on glass, so settings pages match the rest of LOKI.
    func glassRows() -> some View { listRowBackground(GlassRowBackground()) }
    #endif
    func glassCard(radius: CGFloat = 24) -> some View { modifier(GlassCard(radius: radius)) }
    func glassChip() -> some View { modifier(GlassChip()) }
    func glassOrb(tint: Color = .lokiMint) -> some View { modifier(GlassOrb(tint: tint)) }
    /// A round backing: tinted Liquid Glass when it's on, otherwise `fallback`.
    func glassCircle<S: ShapeStyle>(tint: Color, fallback: S, strength: Double = 0.3) -> some View {
        modifier(GlassCircle(tint: tint, fallback: fallback, strength: strength))
    }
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

    /// The same as ago, squeezed for tight spaces: "1h 13m ago". Used instead of shrinking the text.
    static func agoShort(_ date: Date, now: Date = .now) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return "Just now"
        case ..<3600: return "\(Int(seconds / 60))m ago"
        case ..<86_400:
            let hours = Int(seconds / 3600), minutes = Int(seconds.truncatingRemainder(dividingBy: 3600) / 60)
            return hours < 6 && minutes >= 10 ? "\(hours)h \(minutes)m ago" : "\(hours)h ago"
        default:
            let days = Int(seconds / 86_400)
            return days == 1 ? "Yesterday" : "\(days)d ago"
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

    /// The popup after a log: two or three words. The funny line is spoken instead.
    static func bathroom(_ type: BathroomType) -> String {
        type == .pee ? "Pee logged" : "Poop logged"
    }

    /// The popup when a log also earned a badge.
    static func badge(_ title: String) -> String {
        "New badge: \(title)"
    }

    /// Said out loud when a pee or poop is logged. Short, for a quick laugh.
    static func spoken(_ type: BathroomType) -> String {
        if type == .pee {
            return ["Pee logged. Hydrant secured.",
                    "Pee logged. Message delivered to the neighborhood.",
                    "Pee logged. That tree has been notified.",
                    "Pee logged. Territory claimed. Again.",
                    "Pee logged. Splash zone cleared.",
                    "Pee logged. The mailbox will never be the same.",
                    "Pee logged. Leaving a five star review on that bush.",
                    "Pee logged. Dog email, sent.",
                    "Pee logged. Somebody was holding that in.",
                    "Pee logged. Hydration is working."].randomElement()!
        }
        return ["Poop logged. Grab a bag.",
                "Poop logged. Good dog, bad smell.",
                "Poop logged. Bag it like you mean it.",
                "Poop logged. Mission accomplished.",
                "Poop logged. Nature called, and they picked up.",
                "Poop logged. A fine performance. No encore, please.",
                "Poop logged. Lighter by one.",
                "Poop logged. You know what to do. Sorry.",
                "Poop logged. Ten out of ten. Would not touch.",
                "Poop logged. Butt, meet breeze."].randomElement()!
    }

    static func progress(minutes: Int, goal: Int) -> String {
        if minutes >= goal { return "Goal crushed. Nap earned." }
        if minutes == 0 { return "Fresh day. Leash is by the door." }
        return "\(goal - minutes) min to go. The leash believes in you."
    }
}
