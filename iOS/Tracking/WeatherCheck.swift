import CoreLocation
import Foundation
import WeatherKit

/// Settings, Weather on walks, "Check weather now": asks Apple Weather once for where you are and
/// says plainly what came back, or exactly why it didn't. If walks show "--°", this tells why.
@MainActor
final class WeatherCheck: NSObject, CLLocationManagerDelegate {
    static let shared = WeatherCheck()

    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<CLLocation?, Never>?

    func run() async -> String {
        switch manager.authorizationStatus {
        case .denied, .restricted:
            return "Location is off for LOKI, so there's no place to check. Settings app, Privacy & Security, Location Services, LOKI."
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
            return "Allow location for LOKI, then tap Check again."
        default:
            break
        }
        guard let place = await locate() else {
            return "Couldn't find your location just now. Try again outside or in a moment."
        }
        do {
            let current = try await WeatherService.shared.weather(for: WalkWeather.coarse(place), including: .current)
            let metric = UserDefaults.standard.bool(forKey: Units.key)
            let value = current.temperature.converted(to: metric ? .celsius : .fahrenheit).value
            return "Working: \(Int(value.rounded()))° and \(current.condition.description.lowercased()). Walks will show it."
        } catch {
            let text = String(describing: error)
            if text.contains("JWT") || text.contains("401") || text.contains("auth") || text.contains("Authenticator") {
                return "Apple Weather turned LOKI away (not authorized yet). In the Apple Developer site, the app ID needs WeatherKit checked under both Capabilities and App Services, then a new build. Apple can take up to an hour to switch it on."
            }
            return "Apple Weather didn't answer: \(error.localizedDescription)"
        }
    }

    /// For the iPhone's live screen during a walk on the watch: the weather where the iPhone is.
    func updateWalkWeather() async {
        let status = manager.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways,
              let place = await locate(), let found = await WalkWeather.lookUp(place) else { return }
        WalkWeather.shared.apply(celsius: found.celsius, symbol: found.symbol, condition: found.condition)
        // A walk running on the watch gets it too, over the walk's own link to the watch.
        if WatchMirror.shared.isConnected {
            _ = await WatchMirror.shared.send(PhoneCommand(weatherC: found.celsius, weatherSymbol: found.symbol,
                                                           weatherName: found.condition))
        }
    }

    private func locate() async -> CLLocation? {
        if let recent = manager.location, recent.timestamp > Date().addingTimeInterval(-600) { return recent }
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        return await withCheckedContinuation { continuation in
            waiting?.resume(returning: nil)
            waiting = continuation
            manager.requestLocation()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in
            self.waiting?.resume(returning: last)
            self.waiting = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.waiting?.resume(returning: nil)
            self.waiting = nil
        }
    }
}
