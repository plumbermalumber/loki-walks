import CoreMotion
import Foundation

/// Spots sharp wrist flicks (quick twists of the forearm) during a walk or jog.
/// Two flicks the same way within about a second report 2. One flick reports 1.
/// Off unless turned on in the watch settings. Runs only while a walk or jog is going.
///
/// How it tells a flick from normal arm swing: a flick is a fast spin around the axis that runs
/// along the forearm, much faster than the arm is moving any other way. Each flick is one peak:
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

    /// How long after the first flick a second one still counts.
    private let window = 1.1
    /// Two peaks closer than this are one wobbly flick.
    private let minGap = 0.12

    var isRunning: Bool { motion.isDeviceMotionActive }

    func start(jogging: Bool, onFlicks: @escaping (Int) -> Void) {
        guard motion.isDeviceMotionAvailable else { return }
        stop()
        handler = onFlicks
        // Jogging swings the arm harder, so a flick has to be sharper to count.
        // In radians per second: 7 is a brisk twist, well above a walking arm swing (about 2 to 4).
        threshold = jogging ? 10 : 7
        queue.addOperation { [weak self] in self?.clear() }
        motion.deviceMotionUpdateInterval = 1.0 / 50
        motion.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
            guard let self, let data else { return }
            self.check(data.rotationRate, at: Date())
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
