import CoreMotion
import Foundation

/// Spots sharp wrist flicks (quick twists of the forearm) during a walk or jog.
/// Two flicks the same way within about a second report 2. One flick reports 1.
/// Off unless turned on in the watch settings. Runs only while a walk or jog is going.
///
/// How it tells a flick from normal arm swing: flicks only count with the wrist raised, screen up,
/// like checking the time. A swinging arm hangs at your side with the screen facing sideways, so
/// walking and jogging can't set it off, however hard the arms pump. With the wrist up, a flick is
/// a fast spin around the axis that runs along the forearm. Each flick is one peak:
/// it starts when the spin passes the threshold and ends when it settles back down, so the
/// wrist snapping back (a spin the other way) is never counted as a second flick, and two
/// quick flicks are never merged into one.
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
    private var threshold = 7.0

    // Read and written only on `queue`.
    private var inPeak = false
    private var peakSign: Double = 0
    private var direction: Double = 0
    private var count = 0
    private var firstAt = Date.distantPast
    private var lastPeakEnd = Date.distantPast
    /// The last moment the screen was facing up (wrist raised).
    private var lastUp = Date.distantPast

    /// How long after the first flick a second one still counts.
    private let window = 1.1
    /// Two peaks closer than this are one wobbly flick.
    private let minGap = 0.12

    var isRunning: Bool { motion.isDeviceMotionActive }

    func start(jogging: Bool, onFlicks: @escaping (Int) -> Void) {
        guard motion.isDeviceMotionAvailable else { return }
        stop()
        handler = onFlicks
        // In radians per second. With the wrist up the arm is fairly still, so a quick twist of
        // about 5 counts (a jog bounces more, so 6.5 there).
        threshold = jogging ? 6.5 : 5
        queue.addOperation { [weak self] in self?.clear() }
        motion.deviceMotionUpdateInterval = 1.0 / 50
        motion.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
            guard let self, let data else { return }
            let now = Date()
            // Screen facing up: gravity points out the back of the watch.
            if data.gravity.z < -0.45 { self.lastUp = now }
            self.check(data.rotationRate, at: now)
        }
    }

    func stop() {
        if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() }
        queue.addOperation { [weak self] in self?.clear() }
    }

    private func clear() {
        inPeak = false
        peakSign = 0
        direction = 0
        count = 0
    }

    private func check(_ rate: CMRotationRate, at now: Date) {
        // The forearm runs along the watch's x axis (from 9 o'clock to 3 o'clock).
        let twist = abs(rate.x)
        let other = max(abs(rate.y), abs(rate.z))

        // A waiting flick that never got a partner: report it once the window has passed.
        if count > 0, !inPeak, now.timeIntervalSince(firstAt) > window {
            report(count)
        }

        if inPeak {
            // The peak ends when the spin settles to under half the threshold.
            if twist < threshold * 0.5 {
                inPeak = false
                lastPeakEnd = now
            }
            return
        }

        guard twist > threshold, twist > other * 1.3 else { return }
        // Arm down (swinging at your side): never a flick. The twist itself tips the screen,
        // so "up" counts if it was up a moment ago.
        guard now.timeIntervalSince(lastUp) < 0.7 else { return }
        inPeak = true
        guard now.timeIntervalSince(lastPeakEnd) > minGap else { return }
        let sign: Double = rate.x > 0 ? 1 : -1
        if count == 0 {
            direction = sign
            firstAt = now
            count = 1
        } else if sign == direction {
            count += 1
            report(count)
        }
        // A spin the other way is the wrist coming back. Not a flick.
    }

    private func report(_ flicks: Int) {
        let value = min(flicks, 2)
        clear()
        DispatchQueue.main.async { [weak self] in self?.handler?(value) }
    }
}
