import Foundation
import HealthKit
import Observation

/// Notices walks and runs recorded by Apple's Workout app (or any other app)
/// and asks whether a dog came along. Nothing is imported without a yes.
@Observable
final class WorkoutImporter {
    struct Candidate: Identifiable, Hashable {
        let id: UUID
        let kind: ActivityKind
        let start: Date
        let end: Date
        let activeSeconds: Double
        let distanceMeters: Double
    }

    private(set) var candidates: [Candidate] = []
    private let store = HKHealthStore()
    private let answeredKey = "answeredWorkoutIDs"

    private var answered: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: answeredKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: answeredKey) }
    }

    func requestAccess() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let read: Set<HKObjectType> = [HKObjectType.workoutType(), HKQuantityType(.distanceWalkingRunning)]
        try? await store.requestAuthorization(toShare: [], read: read)
    }

    /// Looks back two days for walks and runs that did not come from LOKI.
    func refresh() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let since = Calendar.current.date(byAdding: .day, value: -2, to: .now) ?? .now
        let predicate = HKQuery.predicateForSamples(withStart: since, end: nil)
        let sort = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]

        let workouts: [HKWorkout] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: HKObjectType.workoutType(), predicate: predicate, limit: 20, sortDescriptors: sort) { _, samples, _ in
                continuation.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            store.execute(query)
        }

        let ours = Bundle.main.bundleIdentifier ?? "lokiwalks"
        let skip = answered
        let distanceType = HKQuantityType(.distanceWalkingRunning)
        let found: [Candidate] = workouts.compactMap { workout in
            guard !workout.sourceRevision.source.bundleIdentifier.hasPrefix(ours) else { return nil }
            guard !skip.contains(workout.uuid.uuidString) else { return nil }
            let kind: ActivityKind
            switch workout.workoutActivityType {
            case .walking, .hiking: kind = .walk
            case .running: kind = .jog
            default: return nil
            }
            let meters = workout.statistics(for: distanceType)?.sumQuantity()?.doubleValue(for: .meter()) ?? 0
            return Candidate(id: workout.uuid, kind: kind, start: workout.startDate, end: workout.endDate,
                             activeSeconds: workout.duration, distanceMeters: meters)
        }
        await MainActor.run { self.candidates = found }
    }

    @MainActor
    func answer(_ candidate: Candidate, dogIDs: [UUID]?) {
        if let dogIDs, !dogIDs.isEmpty {
            DataController.shared.insert(ActivityRecord(
                dogIDs: dogIDs, kind: candidate.kind, start: candidate.start, end: candidate.end,
                activeSeconds: candidate.activeSeconds, distanceMeters: candidate.distanceMeters,
                source: .workoutApp))
        }
        answered.insert(candidate.id.uuidString)
        candidates.removeAll { $0.id == candidate.id }
    }
}
