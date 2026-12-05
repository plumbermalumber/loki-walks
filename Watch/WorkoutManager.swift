import Foundation
import CoreLocation
import HealthKit
import Observation
import WatchKit
import WatchConnectivity

/// Runs one workout session at a time. Distance comes from HealthKit, with the
/// watch's own GPS as a backup in case HealthKit reports none.
@Observable
/// Used from the main thread only. Marked Sendable so HealthKit and timer callbacks can reach it
/// (they hop back to the main thread before touching anything).
final class WorkoutManager: NSObject, @unchecked Sendable {
    struct Result {
        let kind: ActivityKind
        let start: Date
        let end: Date
        let activeSeconds: Double
        let distanceMeters: Double
    }

    let healthStore = HKHealthStore()

    private(set) var kind: ActivityKind?
    private(set) var startDate: Date?
    private(set) var isPaused = false
    private(set) var healthDistance: Double = 0
    private(set) var gpsDistance: Double = 0
    /// Beats per minute from the watch's heart sensor, during walks and jogs.
    private(set) var heartRate: Double = 0
    private var routeBuilder: HKWorkoutRouteBuilder?
    var isActive: Bool { session != nil }

    /// Whichever source measured more. HealthKit usually wins; GPS covers gaps.
    var distanceMeters: Double { max(healthDistance, gpsDistance) }

    private var session: HKWorkoutSession?
    /// Who's on this walk, for the iPhone's lock screen. Set by WatchModel before starting.
    var dogLabel = ""
    /// The same dogs by id, so a pee logged on the iPhone counts for the right ones.
    var dogIDs: [UUID] = []
    /// The iPhone's live screen pressed End, or logged a pee or poop. Handled by WatchModel.
    @ObservationIgnored var onPhoneCommand: ((PhoneCommand) -> Void)?
    var metric = false
    /// The timer chime, from the iPhone's settings. Set by WatchModel before starting.
    var chime = ChimeSettings()
    /// The last chime's words, shown on the walk screen for a few seconds.
    private(set) var chimeText: String?
    private var chimeTimer: Timer?
    private var nextChime = 0
    private var lastMirrorSend = Date.distantPast
    private var builder: HKLiveWorkoutBuilder?
    private var saveToHealth = true
    private var endContinuation: CheckedContinuation<Result?, Never>?

    private let location = CLLocationManager()
    private var lastLocation: CLLocation?
    /// Where this walk started (the first good GPS fix), for the Way back screen.
    private(set) var home: CLLocation?
    /// The latest good fix.
    private(set) var here: CLLocation?
    /// Which way you're facing, in degrees from north: the compass if the watch has one,
    /// else your direction of travel. Nil until known.
    private(set) var facing: Double?

    /// Compass bearing from one place to another, in degrees from north.
    static func bearing(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> Double {
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let degrees = atan2(y, x) * 180 / .pi
        return (degrees + 360).truncatingRemainder(dividingBy: 360)
    }
    /// Meters climbed, from GPS altitude, saved as "Elevation Gain" like the Workout app.
    private var elevationGain: Double = 0
    private var lastAltitude: CLLocation?

    override init() {
        super.init()
        location.delegate = self
        location.activityType = .fitness
        location.desiredAccuracy = kCLLocationAccuracyBest
        location.distanceFilter = 5
    }

    /// Seconds spent moving, with pauses removed.
    var elapsed: TimeInterval { builder?.elapsedTime ?? 0 }

    // Everything Apple's Workout app saves for a walk or run, so a LOKI walk counts the same:
    // the workout and its map, calories (active and resting), distance, heart rate, and the
    // running form numbers newer watches measure. Without permission to save each of these,
    // Health would get the workout with no calories or distance attached.
    private static var healthShare: Set<HKSampleType> {
        Set<HKSampleType>([HKObjectType.workoutType(), HKSeriesType.workoutRoute()]).union(workoutSamples)
    }
    private static var healthRead: Set<HKObjectType> {
        Set<HKObjectType>([HKObjectType.workoutType()]).union(workoutSamples.map { $0 as HKObjectType })
    }

    /// True if Health hasn't been asked about something yet (for example, after an update adds a new reading).
    func healthNeedsAsking() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        return await withCheckedContinuation { continuation in
            healthStore.getRequestStatusForAuthorization(toShare: Self.healthShare, read: Self.healthRead) { status, _ in
                continuation.resume(returning: status == .shouldRequest)
            }
        }
    }

    /// Shows Apple Health's permission sheet if there's anything new to ask. One question at a time:
    /// the location question waits until Health is answered, so neither one knocks the other away.
    func requestAuthorization() async {
        if await healthNeedsAsking() {
            try? await healthStore.requestAuthorization(toShare: Self.healthShare, read: Self.healthRead)
        }
        if location.authorizationStatus == .notDetermined {
            location.requestWhenInUseAuthorization()
        }
    }

    /// The sensor readings the watch records during a walk or jog and saves with it.
    static let workoutSamples: Set<HKSampleType> = [
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.basalEnergyBurned),
        HKQuantityType(.distanceWalkingRunning),
        HKQuantityType(.heartRate),
        HKQuantityType(.runningSpeed),
        HKQuantityType(.runningPower),
        HKQuantityType(.runningStrideLength),
        HKQuantityType(.runningVerticalOscillation),
        HKQuantityType(.runningGroundContactTime)
    ]

    static func kind(for activityType: HKWorkoutActivityType) -> ActivityKind {
        switch activityType {
        case .walking, .hiking: return .walk
        case .running: return .jog
        default: return .play
        }
    }

    func start(_ kind: ActivityKind) throws {
        let config = HKWorkoutConfiguration()
        switch kind {
        case .walk: config.activityType = .walking
        case .jog: config.activityType = .running
        default: config.activityType = .play
        }
        config.locationType = kind.tracksDistance ? .outdoor : .unknown

        let session = try HKWorkoutSession(healthStore: healthStore, configuration: config)
        attach(session)
        let start = Date()
        self.startDate = start
        session.startActivity(with: start)
        builder?.beginCollection(withStart: start) { _, _ in }
        mirrorToPhone(session)
        startChime()
    }

    // MARK: Timer chime

    /// Checks once a second while the walk runs. Pauses don't count, because elapsed time stops.
    /// The watch's own silent mode decides whether the chime makes a sound.
    private func startChime() {
        chimeTimer?.invalidate()
        chimeTimer = nil
        guard let kind, chime.applies(to: kind) else { return }
        let marks = chime.marks()
        nextChime = marks.firstIndex { $0 > elapsed } ?? marks.count
        chimeTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.checkChime()
        }
    }

    private func checkChime() {
        guard let kind else { return }
        let marks = chime.marks()
        guard nextChime < marks.count, elapsed >= marks[nextChime] else { return }
        let minutes = Int(marks[nextChime] / 60)
        nextChime += 1
        if chime.sound {
            WKInterfaceDevice.current().play(.notification)
        } else if chime.vibrate {
            WKInterfaceDevice.current().play(.directionUp)
        }
        chimeText = ChimeSettings.line(minutes: minutes, kind: kind, dog: dogLabel)
        Announcer.say(ChimeSettings.spoken(minutes: minutes, kind: kind, dog: dogLabel), enabled: chime.speaks)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.chimeText = nil }
    }

    // MARK: iPhone lock screen

    /// Wakes LOKI on the iPhone with a copy of this workout, so the iPhone can show the
    /// running timer on its lock screen. Nothing else changes if the iPhone isn't around.
    private func mirrorToPhone(_ session: HKWorkoutSession) {
        tellPhoneWalkStarted()
        Task {
            // Tried twice: the first try sometimes fails while the iPhone is waking up.
            for attempt in 0..<2 {
                do {
                    try await session.startMirroringToCompanionDevice()
                    await MainActor.run { self.sendToPhone(force: true) }
                    return
                } catch {
                    // No iPhone nearby or it's turned off. The walk carries on as normal.
                    guard attempt == 0 else { return }
                    try? await Task.sleep(for: .seconds(3))
                    guard self.session === session else { return }
                }
            }
        }
    }

    /// If LOKI is open on the iPhone, tells it right away so its live screen comes up.
    private func tellPhoneWalkStarted() {
        let phone = WCSession.default
        guard phone.activationState == .activated, phone.isReachable, let kind, let startDate else { return }
        let update = MirrorUpdate(kind: kind, start: startDate, dogName: dogLabel,
                                  distanceMeters: 0, metric: metric, paused: false, dogIDs: dogIDs)
        guard let data = try? JSONCoding.encoder.encode(update) else { return }
        phone.sendMessage([SyncKeys.walkLive: data], replyHandler: { _ in }, errorHandler: { _ in })
    }

    /// Sends the latest distance and pause state to the iPhone, at most every 15 seconds.
    func sendToPhone(force: Bool = false) {
        guard let session, let kind, let startDate else { return }
        guard force || Date().timeIntervalSince(lastMirrorSend) > 15 else { return }
        lastMirrorSend = Date()
        let update = MirrorUpdate(kind: kind, start: startDate, dogName: dogLabel,
                                  distanceMeters: distanceMeters, metric: metric, paused: isPaused, dogIDs: dogIDs)
        guard let data = try? JSONCoding.encoder.encode(update) else { return }
        Task { _ = try? await session.sendToRemoteWorkoutSession(data: data) }
    }

    /// Picks a session back up if the app was closed or crashed mid-walk.
    /// Called after a walk is picked back up, so the watch can turn the wrist flick back on.
    @ObservationIgnored var onRecovered: (() -> Void)?

    func recover() {
        healthStore.recoverActiveWorkoutSession { [weak self] session, _ in
            guard let session else { return }
            DispatchQueue.main.async {
                guard let self, self.session == nil else { return }
                self.attach(session)
                self.startDate = session.startDate ?? Date()
                self.startChime()
                self.onRecovered?()
            }
        }
    }

    private func attach(_ session: HKWorkoutSession) {
        let builder = session.associatedWorkoutBuilder()
        let config = session.workoutConfiguration
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: config)
        session.delegate = self
        builder.delegate = self

        self.session = session
        self.builder = builder
        let kind = Self.kind(for: config.activityType)
        self.kind = kind
        self.healthDistance = 0
        self.gpsDistance = 0
        self.lastLocation = nil
        self.elevationGain = 0
        self.lastAltitude = nil
        self.isPaused = session.state == .paused
        if kind.tracksDistance {
            routeBuilder = HKWorkoutRouteBuilder(healthStore: healthStore, device: nil)
            location.startUpdatingLocation()
        } else if location.authorizationStatus == .authorizedWhenInUse || location.authorizationStatus == .authorizedAlways {
            // Play doesn't follow GPS, so one quick fix is enough to look at the weather.
            location.requestLocation()
        }
        Task { @MainActor in
            WalkWeather.shared.reset()
            self.checkWeather(self.location.location)
        }
    }

    // MARK: Weather

    /// Looks at the weather about every 10 minutes (WalkWeather keeps the pace). A heads up for rain
    /// or a storm taps your wrist, shows at the top of the walk, and asks the iPhone to ring too.
    private func checkWeather(_ fix: CLLocation?) {
        guard let fix else { return }
        Task { @MainActor [weak self] in
            let headsUp = await WalkWeather.shared.check(at: fix)
            guard let self, self.isActive else { return }
            if let headsUp { self.warn(headsUp) }
            // The watch couldn't get it (Apple Weather not switched on for the watch app yet,
            // or no internet on the watch): the iPhone looks it up instead.
            if !WalkWeather.shared.hasReading { self.askPhoneForWeather(fix) }
        }
    }

    @ObservationIgnored private var lastPhoneAsk = Date.distantPast
    @ObservationIgnored private var finishing = false

    // MARK: Compass

    /// The compass runs only while the way back is on screen. Left on for a whole walk, it
    /// costs battery for nothing. The rest of the time, the direction you're moving stands in.
    @ObservationIgnored private var compassOn = false

    func startCompass() {
        guard isActive, !compassOn, CLLocationManager.headingAvailable() else { return }
        compassOn = true
        location.startUpdatingHeading()
    }

    func stopCompass() {
        guard compassOn else { return }
        compassOn = false
        location.stopUpdatingHeading()
    }

    @MainActor
    private func askPhoneForWeather(_ fix: CLLocation) {
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated, session.isReachable,
              Date().timeIntervalSince(lastPhoneAsk) > 60 else { return }
        lastPhoneAsk = .now
        let spot = WalkWeather.coarse(fix)
        let place = [spot.coordinate.latitude, spot.coordinate.longitude]
        session.sendMessage([SyncKeys.weatherAsk: place], replyHandler: { reply in
            guard let c = reply["c"] as? Double, let s = reply["s"] as? String, let n = reply["n"] as? String else { return }
            Task { @MainActor in WalkWeather.shared.apply(celsius: c, symbol: s, condition: n) }
        }, errorHandler: { _ in })
    }

    @MainActor
    private func warn(_ headsUp: WeatherHeadsUp) {
        WKInterfaceDevice.current().play(.notification)
        chimeText = headsUp.line
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            if self?.chimeText == headsUp.line { self?.chimeText = nil }
        }
        let session = WCSession.default
        if WCSession.isSupported(), session.activationState == .activated {
            session.transferUserInfo([SyncKeys.weather: headsUp.rawValue])
        }
    }

    func togglePause() {
        guard let session else { return }
        if isPaused { session.resume() } else { session.pause() }
    }

    /// Ends the session. If `saveToHealth` is false the workout is discarded,
    /// so it only lives in LOKI and does not count toward the owner's rings.
    @MainActor
    func end(saveToHealth: Bool) async -> Result? {
        guard let session, endContinuation == nil else { return nil }
        self.saveToHealth = saveToHealth
        // Tell the iPhone first, so its lock screen and Dynamic Island close right away.
        if let kind, let startDate {
            var last = MirrorUpdate(kind: kind, start: startDate, dogName: dogLabel,
                                    distanceMeters: distanceMeters, metric: metric, paused: false, dogIDs: dogIDs)
            last.ended = true
            // Sent without waiting: if the iPhone is away, this must never hold up ending the walk.
            if let data = try? JSONCoding.encoder.encode(last) {
                Task { _ = try? await session.sendToRemoteWorkoutSession(data: data) }
            }
        }
        // What the walk looked like at End, in case HealthKit never answers.
        let atEnd = currentResult(end: Date())
        return await withCheckedContinuation { continuation in
            self.endContinuation = continuation
            if session.state == .ended {
                finish(at: Date())
            } else {
                session.end()
            }
            // Safety net: if HealthKit never confirms the end, finish anyway so End always works.
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
                guard let self, self.endContinuation != nil else { return }
                self.complete(self.currentResult(end: Date()) ?? atEnd)
            }
        }
    }

    /// Last resort (the watch app's own 10 second escape hatch): drop the walk session now.
    @MainActor
    func forceStop() {
        if let session, session.state != .ended { session.end() }
        complete(nil)
    }

    private func currentResult(end: Date) -> Result? {
        guard let kind, let startDate else { return nil }
        return Result(kind: kind, start: startDate, end: end,
                      activeSeconds: builder?.elapsedTime ?? end.timeIntervalSince(startDate),
                      distanceMeters: distanceMeters)
    }

    /// Clears the session and hands the result to whoever pressed End (if anyone).
    private func complete(_ result: Result?) {
        reset()
        let waiting = endContinuation
        endContinuation = nil
        waiting?.resume(returning: result)
    }

    private func finish(at endDate: Date) {
        // Already wrapping up this walk (HealthKit's signal and End can both get here).
        guard !finishing else { return }
        finishing = true
        location.stopUpdatingLocation()
        guard let builder, let session, let result = currentResult(end: endDate) else {
            complete(nil)
            return
        }
        // Walks and jogs go to Apple Health (with heart rate, calories and the GPS route),
        // just like Apple's Workout app. Play sessions never do.
        let keep = saveToHealth && result.kind.tracksDistance
        let route = routeBuilder
        // The same details the Workout app adds: outdoors, and how much you climbed.
        var details: [String: Any] = [HKMetadataKeyIndoorWorkout: false]
        if elevationGain >= 1 {
            details[HKMetadataKeyElevationAscended] = HKQuantity(unit: .meter(), doubleValue: elevationGain.rounded())
        }
        builder.endCollection(withEnd: endDate) { [weak self] _, _ in
            if keep {
                // Details first, then save, so they're on the workout when it lands in Health.
                builder.addMetadata(details) { _, _ in
                    builder.finishWorkout { workout, _ in
                        if let workout, let route { route.finishRoute(with: workout, metadata: nil) { _, _ in } }
                    }
                }
            } else {
                builder.discardWorkout()
                route?.discard()
            }
            DispatchQueue.main.async {
                // Only if this is still the same walk (the safety net may have finished it already).
                guard let self, self.session === session else { return }
                self.complete(result)
            }
        }
    }

    private func reset() {
        finishing = false
        chimeTimer?.invalidate()
        chimeTimer = nil
        chimeText = nil
        location.stopUpdatingLocation()
        stopCompass()
        home = nil
        here = nil
        facing = nil
        routeBuilder = nil
        heartRate = 0
        session = nil
        builder = nil
        kind = nil
        startDate = nil
        isPaused = false
        healthDistance = 0
        gpsDistance = 0
        lastLocation = nil
        elevationGain = 0
        lastAltitude = nil
    }
}

extension WorkoutManager: HKWorkoutSessionDelegate {
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState, date: Date) {
        DispatchQueue.main.async {
            self.isPaused = toState == .paused
            if toState == .paused { self.lastLocation = nil }
            if toState == .paused || toState == .running { self.sendToPhone(force: true) }
            if toState == .ended, self.session === workoutSession, self.builder != nil { self.finish(at: date) }
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async {
            guard self.session === workoutSession else { return }
            self.complete(nil)
        }
    }

    /// A message from the iPhone's live screen for this walk.
    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        let commands = data.compactMap { try? JSONCoding.decoder.decode(PhoneCommand.self, from: $0) }
        guard !commands.isEmpty else { return }
        DispatchQueue.main.async {
            guard self.session === workoutSession else { return }
            for command in commands { self.onPhoneCommand?(command) }
        }
    }
}

extension WorkoutManager: HKLiveWorkoutBuilderDelegate {
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let heartType = HKQuantityType(.heartRate)
        if collectedTypes.contains(heartType),
           let bpm = workoutBuilder.statistics(for: heartType)?.mostRecentQuantity()?
            .doubleValue(for: HKUnit.count().unitDivided(by: .minute())) {
            DispatchQueue.main.async { self.heartRate = bpm }
        }
        let distanceType = HKQuantityType(.distanceWalkingRunning)
        guard collectedTypes.contains(distanceType),
              let sum = workoutBuilder.statistics(for: distanceType)?.sumQuantity() else { return }
        let meters = sum.doubleValue(for: .meter())
        DispatchQueue.main.async {
            self.healthDistance = meters
            self.sendToPhone()
        }
    }
}

extension WorkoutManager: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for fix in locations {
            guard !isPaused, fix.horizontalAccuracy >= 0, fix.horizontalAccuracy <= 25 else { continue }
            if let last = lastLocation {
                let step = fix.distance(from: last)
                if step < 100 { gpsDistance += step }
            }
            lastLocation = fix
            if home == nil { home = fix }
            here = fix
            // No compass: the direction you're moving stands in for it.
            if !compassOn, fix.course >= 0, fix.speed > 0.5 { facing = fix.course }
            // Count only clear climbs, so GPS altitude wobble doesn't add fake hills.
            if fix.verticalAccuracy > 0, fix.verticalAccuracy <= 10 {
                if let base = lastAltitude {
                    let rise = fix.altitude - base.altitude
                    if rise >= 2 { elevationGain += rise; lastAltitude = fix }
                    else if rise <= -2 { lastAltitude = fix }
                } else {
                    lastAltitude = fix
                }
            }
        }
        // Saved with the workout so Apple Health shows the route on a map.
        let good = locations.filter { $0.horizontalAccuracy >= 0 && $0.horizontalAccuracy <= 25 }
        if !isPaused, !good.isEmpty { routeBuilder?.insertRouteData(good) { _, _ in } }
        sendToPhone()
        if isActive { checkWeather(locations.last) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // No fix right now. GPS keeps trying, and the weather waits for the next one.
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        guard newHeading.headingAccuracy >= 0 else { return }
        let degrees = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        DispatchQueue.main.async { self.facing = degrees }
    }
}
