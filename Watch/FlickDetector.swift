import CoreMotion
import Foundation

/// Spots a sharp wrist flick (a quick twist of the forearm) during a walk or jog.
/// Flicks close together are counted: one flick, then a short pause, reports 1; two quick flicks report 2.
/// Off unless turned on in the watch settings. Runs only while a walk or jog is going.
final class FlickDetector {
    private let motion = CMMotionManager()
    private let queue = OperationQueue.main
    private var handler: ((Int) -> Void)?
    private var threshold = 10.0
    private var count = 0
    /// Which way the first flick twisted. A flick snaps back the other way, and that snap-back isn't a second flick.
    private var direction: Double = 0
    private var lastFlick = Date.distantPast
    private var report: DispatchWorkItem?

    /// How long to wait for a second flick.
    private let window = 0.9
    /// A flick swings back, so ignore the bounce right after one.
    private let refractory = 0.4

    var isRunning: Bool { motion.isDeviceMotionActive }

    func start(jogging: Bool, onFlicks: @escaping (Int) -> Void) {
        guard motion.isDeviceMotionAvailable else { return }
        stop()
        handler = onFlicks
        // Jogging swings the arm harder, so a flick has to be sharper to count.
        threshold = jogging ? 14 : 11
        motion.deviceMotionUpdateInterval = 1.0 / 50
        motion.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
            guard let self, let data else { return }
            self.check(data.rotationRate)
        }
    }

    func stop() {
        if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() }
        report?.cancel()
        report = nil
        count = 0
        direction = 0
    }

    private func check(_ rate: CMRotationRate) {
        // A twist of the forearm is a fast spin around the watch's x axis, much faster than the other two.
        let twist = abs(rate.x)
        let other = max(abs(rate.y), abs(rate.z))
        guard twist > threshold, twist > other * 1.6 else { return }
        let now = Date()
        guard now.timeIntervalSince(lastFlick) > refractory else { return }
        let sign: Double = rate.x > 0 ? 1 : -1
        if count == 0 {
            direction = sign
        } else if sign != direction {
            // The wrist coming back after the first flick. Not a second flick, so ignore it.
            return
        }
        lastFlick = now
        count += 1
        report?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let flicks = min(self.count, 2)
            self.count = 0
            self.direction = 0
            self.handler?(flicks)
        }
        report = item
        DispatchQueue.main.asyncAfter(deadline: .now() + window, execute: item)
    }
}
