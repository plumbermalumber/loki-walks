import Foundation
import HealthKit
import Observation

/// Runs one workout session at a time. GPS distance comes from HealthKit for outdoor walks and jogs.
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
    private(set) var distanceMeters: Double = 0
    var isActive: Bool { session != nil }

    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var saveToHealth = true
    private var endContinuation: CheckedContinuation<Result?, Never>?

    /// Seconds spent moving, with pauses removed.
    var elapsed: TimeInterval { builder?.elapsedTime ?? 0 }

    func requestAuthorization() async {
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

    func start(_ kind: ActivityKind) throws {
        let config = HKWorkoutConfiguration()
        switch kind {
        case .walk: config.activityType = .walking
        case .jog: config.activityType = .running
        default: config.activityType = .play
        }
        config.locationType = kind.tracksDistance ? .outdoor : .unknown

        let session = try HKWorkoutSession(healthStore: healthStore, configuration: config)
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: config)
        session.delegate = self
        builder.delegate = self

        self.session = session
        self.builder = builder
        self.kind = kind
        self.distanceMeters = 0
        self.isPaused = false

        let start = Date()
        self.startDate = start
        session.startActivity(with: start)
        builder.beginCollection(withStart: start) { _, _ in }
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
        guard let builder, let kind, let startDate else {
            endContinuation?.resume(returning: nil)
            endContinuation = nil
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
        session = nil
        builder = nil
        kind = nil
        startDate = nil
        isPaused = false
        distanceMeters = 0
    }
}

extension WorkoutManager: HKWorkoutSessionDelegate {
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState, date: Date) {
        DispatchQueue.main.async {
            self.isPaused = toState == .paused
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
        DispatchQueue.main.async { self.distanceMeters = meters }
    }
}
