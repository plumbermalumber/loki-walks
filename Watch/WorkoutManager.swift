import Foundation
import CoreLocation
import HealthKit
import Observation

/// Runs one workout session at a time. Distance comes from HealthKit, with the
/// watch's own GPS as a backup in case HealthKit reports none.
@Observable
final class WorkoutManager: NSObject {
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
    var isActive: Bool { session != nil }

    /// Whichever source measured more. HealthKit usually wins; GPS covers gaps.
    var distanceMeters: Double { max(healthDistance, gpsDistance) }

    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var saveToHealth = true
    private var endContinuation: CheckedContinuation<Result?, Never>?

    private let location = CLLocationManager()
    private var lastLocation: CLLocation?

    override init() {
        super.init()
        location.delegate = self
        location.activityType = .fitness
        location.desiredAccuracy = kCLLocationAccuracyBest
        location.distanceFilter = 5
    }

    /// Seconds spent moving, with pauses removed.
    var elapsed: TimeInterval { builder?.elapsedTime ?? 0 }

    func requestAuthorization() async {
        if location.authorizationStatus == .notDetermined {
            location.requestWhenInUseAuthorization()
        }
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        let read: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.distanceWalkingRunning),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.heartRate)
        ]
        try? await healthStore.requestAuthorization(toShare: share, read: read)
    }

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
    }

    /// Picks a session back up if the app was closed or crashed mid-walk.
    func recover() {
        healthStore.recoverActiveWorkoutSession { [weak self] session, _ in
            guard let session else { return }
            DispatchQueue.main.async {
                guard let self, self.session == nil else { return }
                self.attach(session)
                self.startDate = session.startDate ?? Date()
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
        self.isPaused = session.state == .paused
        if kind.tracksDistance { location.startUpdatingLocation() }
    }

    func togglePause() {
        guard let session else { return }
        if isPaused { session.resume() } else { session.pause() }
    }

    /// Ends the session. If `saveToHealth` is false the workout is discarded,
    /// so it only lives in LOKI and does not count toward the owner's rings.
    func end(saveToHealth: Bool) async -> Result? {
        guard let session else { return nil }
        self.saveToHealth = saveToHealth
        return await withCheckedContinuation { continuation in
            self.endContinuation = continuation
            session.end()
        }
    }

    private func finish(at endDate: Date) {
        location.stopUpdatingLocation()
        guard let builder, let kind, let startDate else {
            endContinuation?.resume(returning: nil)
            endContinuation = nil
            reset()
            return
        }
        let result = Result(kind: kind, start: startDate, end: endDate,
                            activeSeconds: builder.elapsedTime, distanceMeters: distanceMeters)
        let keep = saveToHealth
        builder.endCollection(withEnd: endDate) { [weak self] _, _ in
            if keep {
                builder.finishWorkout { _, _ in }
            } else {
                builder.discardWorkout()
            }
            DispatchQueue.main.async {
                self?.reset()
                self?.endContinuation?.resume(returning: result)
                self?.endContinuation = nil
            }
        }
    }

    private func reset() {
        location.stopUpdatingLocation()
        session = nil
        builder = nil
        kind = nil
        startDate = nil
        isPaused = false
        healthDistance = 0
        gpsDistance = 0
        lastLocation = nil
    }
}

extension WorkoutManager: HKWorkoutSessionDelegate {
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState, date: Date) {
        DispatchQueue.main.async {
            self.isPaused = toState == .paused
            if toState == .paused { self.lastLocation = nil }
            if toState == .ended { self.finish(at: date) }
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async {
            self.endContinuation?.resume(returning: nil)
            self.endContinuation = nil
            self.reset()
        }
    }
}

extension WorkoutManager: HKLiveWorkoutBuilderDelegate {
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let distanceType = HKQuantityType(.distanceWalkingRunning)
        guard collectedTypes.contains(distanceType),
              let sum = workoutBuilder.statistics(for: distanceType)?.sumQuantity() else { return }
        let meters = sum.doubleValue(for: .meter())
        DispatchQueue.main.async { self.healthDistance = meters }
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
        }
    }
}
