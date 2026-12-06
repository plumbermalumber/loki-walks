import CoreMotion
import Foundation

/// Spots a double wrist flick (two sharp snaps of the wrist, like shaking down a thermometer)
/// during a walk or jog, with the arm in any position. Reports 2 for a double flick.
/// Off unless turned on in the watch settings. Runs only while a walk or jog is going
/// (and on the Practice screen).
///
/// How it tells a flick from normal arm swing: a flick spins the wrist far faster than walking
/// ever does (arm swing turns it at 2 to 4 radians a second, jogging up to about 6; a snap goes
/// past 8), with a jolt at the same moment. It watches the spin first, then checks the jolt.
/// One flick snaps out and back, which can look like two spins close together, so spins closer
/// than a quarter second count as one. Two flicks up to 1.2 seconds apart are a double flick.
/// The first one ticks lightly on the wrist. A single flick never logs anything.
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
    /// Every fast spin, flick or not, with how hard it was (spin, jolt) and whether it counted.
    /// Used by the Practice screen so a flick can be tuned.
    var onSpin: ((_ spin: Double, _ jolt: Double, _ length: Double, _ counted: Bool) -> Void)?
    /// With a lab listening, spins from this speed up are reported too (they never count).
    private let labFloor = 4.0
    /// Where a spin starts being watched: the flick speed, or lower while a lab listens.
    private var entry: Double { onSpin == nil ? twist : min(twist, labFloor) }
    /// In radians per second, the spin that starts a flick.
    private var twist = 8.0
    /// In g, the jolt that has to come with it.
    private var jolt = 1.5

    // Read and written only on `queue`.
    private var inPeak = false
    private var peakStart = Date.distantPast
    private var peakSpin = 0.0
    private var peakJolt = 0.0
    private var firstAt: Date?
    private var quietUntil = Date.distantPast

    /// Spins closer than this are one flick (out and back).
    private let merge = 0.25
    /// The second flick has to come within this long of the first.
    private let window = 1.2

    func start(jogging: Bool, onFlicks: @escaping (Int) -> Void) {
        guard motion.isDeviceMotionAvailable else { return }
        stop()
        handler = onFlicks
        twist = jogging ? 10.0 : 8.0
        jolt = jogging ? 2.2 : 1.5
        queue.addOperation { [weak self] in self?.clear() }
        motion.deviceMotionUpdateInterval = 1.0 / 100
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
        peakSpin = 0
        peakJolt = 0
        firstAt = nil
    }

    private func check(_ data: CMDeviceMotion, at now: Date) {
        let a = data.userAcceleration
        let g = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
        let r = data.rotationRate
        let spin = (r.x * r.x + r.y * r.y + r.z * r.z).squareRoot()

        // A first flick that never got a partner: forget it.
        if let first = firstAt, !inPeak, now.timeIntervalSince(first) > window { firstAt = nil }
        // Just logged one: ignore the wrist settling down.
        guard now >= quietUntil else { return }

        if inPeak {
            peakSpin = max(peakSpin, spin)
            peakJolt = max(peakJolt, g)
            let long = now.timeIntervalSince(peakStart)
            // Still spinning fast. Spinning for ages is something else (a long shake, a fall).
            guard spin < entry * 0.5 else {
                if long > 0.8 { inPeak = false; firstAt = nil }
                return
            }
            inPeak = false
            let counts = peakSpin >= twist && peakJolt >= jolt && long < 0.5
            let (s, j) = (peakSpin, peakJolt)
            DispatchQueue.main.async { [weak self] in self?.onSpin?(s, j, long, counts) }
            if counts { counted(at: peakStart) }
            return
        }

        guard spin > entry else { return }
        inPeak = true
        peakStart = now
        peakSpin = spin
        peakJolt = g
    }

    /// One flick, counted from when its spin began.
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
            DispatchQueue.main.async { [weak self] in self?.handler?(1) }
            return
        }
        firstAt = nil
        quietUntil = Date().addingTimeInterval(1.5)
        DispatchQueue.main.async { [weak self] in self?.handler?(2) }
    }
}
