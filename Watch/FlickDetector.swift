import CoreMotion
import Foundation

/// Spots a double wrist flick (two sharp snaps of the wrist, like shaking down a thermometer)
/// during a walk or jog, with the arm in any position. Reports 2 for a double flick.
/// Off unless turned on in the watch settings. Runs only while a walk or jog is going.
///
/// How it tells a flick from normal arm swing: a flick is a short, violent jolt, both a burst of
/// speed and a fast twist at the same moment. A swinging arm moves smoothly, well under the jolt
/// needed, even when jogging (which needs a harder jolt). One flick snaps out and back, which
/// can look like two jolts close together, so jolts closer than 0.18 seconds count as one.
/// Two jolts up to 1.3 seconds apart are a double flick. The first one ticks lightly on the
/// wrist. A single jolt (a tug on the leash, a bump) never logs anything.
final class FlickDetector {
    private let motion = CMMotionManager()
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "loki.flick"
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .userInteractive
        return q
    }()
    private var handler: ((Int) -> Void)?
    /// In g, the jolt needed. Normal walking arm swing stays well under 1.
    private var jolt = 1.4
    /// In radians per second, the twist that has to come with the jolt.
    private var twist = 2.0

    // Read and written only on `queue`.
    private var inPeak = false
    private var peakStart = Date.distantPast
    private var peakTwist = 0.0
    /// The last moment the wrist was twisting hard. A real flick often twists a split
    /// second before the jolt peaks, so a twist just before counts too.
    private var lastTwistAt = Date.distantPast
    private var firstAt: Date?
    private var quietUntil = Date.distantPast

    /// Jolts closer than this are one flick (out and back).
    private let merge = 0.18
    /// The second flick has to come within this long of the first.
    private let window = 1.3

    var isRunning: Bool { motion.isDeviceMotionActive }

    func start(jogging: Bool, onFlicks: @escaping (Int) -> Void) {
        guard motion.isDeviceMotionAvailable else { return }
        stop()
        handler = onFlicks
        jolt = jogging ? 2.2 : 1.4
        twist = jogging ? 3.0 : 2.0
        queue.addOperation { [weak self] in self?.clear() }
        motion.deviceMotionUpdateInterval = 1.0 / 60
        motion.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
            guard let self, let data else { return }
            self.check(data, at: Date())
        }
    }

    func stop() {
        if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() }
        queue.addOperation { [weak self] in self?.clear() }
    }

    private func clear() {
        inPeak = false
        peakTwist = 0
        firstAt = nil
        lastTwistAt = .distantPast
    }

    private func check(_ data: CMDeviceMotion, at now: Date) {
        let a = data.userAcceleration
        let g = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
        let r = data.rotationRate
        let spin = (r.x * r.x + r.y * r.y + r.z * r.z).squareRoot()

        if spin >= twist { lastTwistAt = now }
        // A first flick that never got a partner: forget it.
        if let first = firstAt, !inPeak, now.timeIntervalSince(first) > window { firstAt = nil }
        // Just logged one: ignore the wrist settling down.
        guard now >= quietUntil else { return }

        if inPeak {
            peakTwist = max(peakTwist, spin)
            // The jolt is over once it drops well below the threshold.
            guard g < jolt * 0.5 else { return }
            inPeak = false
            // Too long to be a snap of the wrist (a stumble, a long pull): not a flick.
            guard now.timeIntervalSince(peakStart) < 0.5 else { return }
            // It has to twist too: during the jolt, or just before it.
            let twisted = peakTwist >= twist || peakStart.timeIntervalSince(lastTwistAt) < 0.2
            guard twisted else { return }
            counted(at: peakStart)
            return
        }

        guard g > jolt else { return }
        inPeak = true
        peakStart = now
        peakTwist = spin
    }

    /// One flick, counted from when its jolt began.
    private func counted(at start: Date) {
        guard let first = firstAt else {
            firstAt = start
            // A light tick for the first flick, so you can feel it counted and flick again.
            DispatchQueue.main.async { [weak self] in self?.handler?(1) }
            return
        }
        let gap = start.timeIntervalSince(first)
        // Out and back of the same flick.
        guard gap >= merge else { return }
        guard gap <= window else {
            firstAt = start
            return
        }
        firstAt = nil
        quietUntil = Date().addingTimeInterval(1.5)
        DispatchQueue.main.async { [weak self] in self?.handler?(2) }
    }
}
