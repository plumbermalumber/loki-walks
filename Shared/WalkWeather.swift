import Foundation
import CoreLocation
import Observation
import WeatherKit

/// What the sky is doing, from Apple Weather. LOKI isn't a weather app: during a walk it looks
/// at the weather where you are about every 10 minutes, shows the temperature, and gives one
/// heads up if rain or a storm is here or on its way. It uses the location you already allowed
/// for walks, and asks for nothing else.
enum WeatherHeadsUp: String, CaseIterable {
    case rainSoon, raining, stormSoon, storming

    var line: String {
        switch self {
        case .rainSoon: return "Rain on the way. Maybe head home soon."
        case .raining: return "It's raining. Towel ready for paws."
        case .stormSoon: return "Storm on the way. Time to head home."
        case .storming: return "Storm overhead. Head for cover."
        }
    }

    var title: String {
        switch self {
        case .rainSoon: return "Rain soon"
        case .raining: return "Raining"
        case .stormSoon: return "Storm coming"
        case .storming: return "Storm"
        }
    }

    var symbol: String {
        switch self {
        case .rainSoon, .raining: return "cloud.rain.fill"
        case .stormSoon, .storming: return "cloud.bolt.rain.fill"
        }
    }
}

@MainActor
@Observable
final class WalkWeather {
    static let shared = WalkWeather()

    /// Rain and storm heads ups during walks. On unless turned off.
    nonisolated static let alertsKey = "weather.alerts"
    /// On the watch: show heart rate instead of the weather during a walk.
    nonisolated static let heartKey = "walk.showHeartRate"
    /// The iPhone's AI weather heads up during walks. On by default once AI helpers are on.
    nonisolated static let aiKey = "ai.weatherTake"
    /// Apple asks that weather shown in an app names where it came from.
    nonisolated static let legalURL = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!

    nonisolated static var alertsOn: Bool { UserDefaults.standard.object(forKey: alertsKey) as? Bool ?? true }

    private(set) var temperature: Measurement<UnitTemperature>?
    private(set) var symbol: String?
    private(set) var conditionName: String?
    /// Why the last look at the weather failed, in plain words, or nil if it worked.
    /// Shown in the watch's settings, so "--°" on a walk can be explained.
    private(set) var problem: String?

    /// The next hour in plain words ("Rain starting in about 15 min", "No rain in the next hour"),
    /// from Apple Weather's next-hour rain forecast (radar based, where Apple has it), or else the
    /// hourly forecast.
    private(set) var rainOutlook: String?
    /// The forecast about an hour from now.
    private(set) var laterTemperature: Measurement<UnitTemperature>?
    private(set) var laterSymbol: String?
    private(set) var laterChance: Double?
    /// When the last forecast arrived, so the iPhone's AI line knows to refresh.
    private(set) var forecastAt: Date?

    private var told: Set<WeatherHeadsUp> = []
    private var lastCheck = Date.distantPast
    private var checking = false
    private let every: TimeInterval = 600

    /// A new walk: forget the last walk's weather and heads ups.
    func reset() {
        temperature = nil
        symbol = nil
        conditionName = nil
        rainOutlook = nil
        laterTemperature = nil
        laterSymbol = nil
        laterChance = nil
        forecastAt = nil
        told = []
        lastCheck = .distantPast
    }

    /// Weather the other device looked up (the iPhone, for the watch). Celsius.
    func apply(celsius: Double, symbol: String, condition: String) {
        temperature = Measurement(value: celsius, unit: .celsius)
        self.symbol = symbol
        conditionName = condition
        problem = nil
    }

    /// True once this walk has a temperature to show.
    var hasReading: Bool { temperature != nil }

    /// The spot rounded to about half a mile, which is all the weather needs. This is what goes to
    /// Apple Weather (and from the watch to the iPhone), never the exact place.
    nonisolated static func coarse(_ location: CLLocation) -> CLLocation {
        func round(_ degrees: Double) -> Double { (degrees * 100).rounded() / 100 }
        return CLLocation(latitude: round(location.coordinate.latitude), longitude: round(location.coordinate.longitude))
    }

    /// The weather right here, once, without heads ups. Used by the iPhone to answer the watch.
    static func lookUp(_ location: CLLocation) async -> (celsius: Double, symbol: String, condition: String)? {
        guard let current = try? await WeatherService.shared.weather(for: coarse(location), including: .current) else { return nil }
        return (current.temperature.converted(to: .celsius).value, current.symbolName, current.condition.description)
    }

    /// The iPhone's look for its live screen: now and the next hour. Returns now, for the watch.
    func refresh(at location: CLLocation) async -> (celsius: Double, symbol: String, condition: String)? {
        guard let result = try? await WeatherService.shared.weather(for: Self.coarse(location),
                                                                     including: .current, .minute, .hourly) else { return nil }
        let current = result.0
        apply(celsius: current.temperature.converted(to: .celsius).value, symbol: current.symbolName,
              condition: current.condition.description)
        applyForecast(minutes: result.1, hourly: result.2)
        return (current.temperature.converted(to: .celsius).value, current.symbolName, current.condition.description)
    }

    private func applyForecast(minutes: Forecast<MinuteWeather>?, hourly: Forecast<HourWeather>) {
        let now = Date()
        let upcoming = (minutes?.forecast ?? []).filter { $0.date >= now.addingTimeInterval(-60) }
        let wet: (MinuteWeather) -> Bool = { $0.precipitationChance >= 0.5 }
        if let first = upcoming.first {
            if wet(first) {
                if let dry = upcoming.first(where: { !wet($0) }) {
                    rainOutlook = "Rain easing in about \(Self.minutesAway(dry.date, now)) min"
                } else {
                    rainOutlook = "Rain for the next hour"
                }
            } else if let start = upcoming.first(where: wet) {
                rainOutlook = "Rain starting in about \(Self.minutesAway(start.date, now)) min"
            } else {
                rainOutlook = "No rain in the next hour"
            }
        } else if let next = hourly.forecast.first(where: { $0.date > now }) {
            let chance = Int((next.precipitationChance * 100).rounded())
            rainOutlook = chance >= 20 ? "\(chance)% chance of rain next hour" : "Dry for the next hour"
        } else {
            rainOutlook = nil
        }
        if let later = hourly.forecast.first(where: { $0.date >= now.addingTimeInterval(45 * 60) }) {
            laterTemperature = later.temperature
            laterSymbol = later.symbolName
            laterChance = later.precipitationChance
        }
        forecastAt = now
    }

    private static func minutesAway(_ date: Date, _ now: Date) -> Int {
        max(1, Int((date.timeIntervalSince(now) / 60).rounded()))
    }

    func laterText(metric: Bool) -> String? {
        guard let laterTemperature else { return nil }
        return "\(Int(laterTemperature.converted(to: metric ? .celsius : .fahrenheit).value.rounded()))°"
    }

    /// The forecast in plain facts, for the iPhone's optional AI heads up.
    func forecastFacts(metric: Bool) -> String? {
        guard let now = temperatureText(metric: metric) else { return nil }
        let unit = metric ? "C" : "F"
        var parts = ["Now \(now)\(unit), \((conditionName ?? "").lowercased())."]
        if let rainOutlook { parts.append(rainOutlook + ".") }
        if let later = laterText(metric: metric) {
            let chance = Int(((laterChance ?? 0) * 100).rounded())
            parts.append("In an hour \(later)\(unit), \(chance)% chance of rain.")
        }
        return parts.joined(separator: " ")
    }

    func temperatureText(metric: Bool) -> String? {
        guard let temperature else { return nil }
        let value = temperature.converted(to: metric ? .celsius : .fahrenheit).value
        return "\(Int(value.rounded()))°"
    }

    /// Looks at the weather here at most every 10 minutes. Returns a heads up the first time
    /// each kind shows up on this walk, and nil otherwise (or when there's no signal).
    func check(at location: CLLocation?) async -> WeatherHeadsUp? {
        guard let location, !checking, Date().timeIntervalSince(lastCheck) >= every else { return nil }
        checking = true
        defer { checking = false }
        lastCheck = .now
        do {
            let (current, minutes, hourly) = try await WeatherService.shared.weather(for: Self.coarse(location),
                                                                                      including: .current, .minute, .hourly)
            temperature = current.temperature
            symbol = current.symbolName
            conditionName = current.condition.description
            problem = nil
            applyForecast(minutes: minutes, hourly: hourly)

            let now = Date()
            let next = hourly.forecast.first { $0.date > now }
            let nowLevel = Self.level(current.condition)
            var nextLevel = next.map { Self.level($0.condition) } ?? .clear
            if nextLevel == .clear, let next, next.precipitationChance >= 0.6 { nextLevel = .rain }

            guard Self.alertsOn else { return nil }
            let headsUp: WeatherHeadsUp?
            switch (nowLevel, nextLevel) {
            case (.storm, _): headsUp = .storming
            case (_, .storm): headsUp = .stormSoon
            case (.rain, _): headsUp = .raining
            case (_, .rain): headsUp = .rainSoon
            default: headsUp = nil
            }
            guard let headsUp, !told.contains(headsUp) else { return nil }
            // Once a storm was called out, rain alone isn't news.
            if (headsUp == .raining || headsUp == .rainSoon), told.contains(.storming) || told.contains(.stormSoon) { return nil }
            if headsUp == .rainSoon, told.contains(.raining) { return nil }
            if headsUp == .stormSoon, told.contains(.storming) { return nil }
            told.insert(headsUp)
            return headsUp
        } catch {
            let text = String(describing: error)
            problem = (text.contains("JWT") || text.contains("Authenticator") || text.contains("401"))
                ? "Apple Weather hasn't switched LOKI on yet (WeatherKit for the watch app ID)."
                : "Apple Weather didn't answer: \(error.localizedDescription)"
            // No signal, or WeatherKit isn't switched on yet. The walk carries on as normal.
            lastCheck = Date().addingTimeInterval(-every + 120)
            return nil
        }
    }

    private enum Level { case clear, rain, storm }

    private static func level(_ condition: WeatherCondition) -> Level {
        switch condition {
        case .thunderstorms, .isolatedThunderstorms, .scatteredThunderstorms, .strongStorms,
             .tropicalStorm, .hurricane:
            return .storm
        case .rain, .heavyRain, .drizzle, .sunShowers, .freezingRain, .freezingDrizzle,
             .sleet, .hail, .wintryMix:
            return .rain
        default:
            return .clear
        }
    }
}
