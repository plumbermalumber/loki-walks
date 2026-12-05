import CoreMotion
import UIKit

/// Optional (Settings, AirPods on walks): during a walk, nod twice to log a pee, shake your head
/// twice to log a poop. Works while music or a podcast plays, because it reads how your head
/// moves, not the AirPods buttons. Needs AirPods Pro, AirPods Max, AirPods (3rd generation)
/// or newer, or Beats with head tracking. LOKI says it back, so you know it worked.
///
/// How it tells a nod from walking: walking bobs your head gently. A nod is a fast swing down
/// and back up. Two nods are four fast swings in a row, each the opposite way of the last,
/// all within about two seconds, and mostly up and down. A shake is the same, side to side.
/// Looking around once (a swing and back) is only two swings, so it never counts.
/// Motion data stays on this iPhone.
@MainActor
final class HeadGestures {
    static let shared = HeadGestures()
    static let key = "airpods.headGestures"
    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }

    private let manager = CMHeadphoneMotionManager()
    private(set) var running = false

    private var lastTime: TimeInterval?
    private var lastPitch = 0.0
    private var lastYaw = 0.0
    private var nods = SwingCounter()
    private var shakes = SwingCounter()
    private var quietUntil: TimeInterval = 0

    /// True if these headphones can do it (checked when the walk starts).
    var available: Bool { manager.isDeviceMotionAvailable }

    /// Starts listening, if it's switched on. Safe to call more than once.
    func start() {
        guard Self.isOn, !running, manager.isDeviceMotionAvailable else { return }
        let status = CMHeadphoneMotionManager.authorizationStatus()
        guard status != .denied, status != .restricted else { return }
        running = true
        reset()
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            MainActor.assumeIsolated { self?.process(motion) }
        }
    }

    func stop() {
        guard running else { return }
        running = false
        manager.stopDeviceMotionUpdates()
        reset()
    }

    /// Shows the Motion permission question now (from Settings), instead of mid walk.
    func askPermission() {
        guard CMHeadphoneMotionManager.authorizationStatus() == .notDetermined, !running else { return }
        manager.startDeviceMotionUpdates(to: .main) { [weak self] _, _ in
            MainActor.assumeIsolated {
                guard let self, !self.running else { return }
                self.manager.stopDeviceMotionUpdates()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, !self.running else { return }
            self.manager.stopDeviceMotionUpdates()
        }
    }

    private func reset() {
        lastTime = nil
        nods = SwingCounter()
        shakes = SwingCounter()
    }

    private func process(_ motion: CMDeviceMotion) {
        let t = motion.timestamp
        let pitch = motion.attitude.pitch
        let yaw = motion.attitude.yaw
        defer { lastTime = t; lastPitch = pitch; lastYaw = yaw }
        guard let last = lastTime else { return }
        let dt = t - last
        guard dt > 0.005, dt < 0.25 else { return }
        // How fast the head turns, up and down and side to side, in radians per second.
        let vPitch = (pitch - lastPitch) / dt
        var dYaw = yaw - lastYaw
        if dYaw > .pi { dYaw -= 2 * .pi } else if dYaw < -.pi { dYaw += 2 * .pi }
        let vYaw = dYaw / dt
        guard t >= quietUntil else { return }

        if nods.feed(vPitch, other: vYaw, at: t) {
            logged(.pee, at: t)
        } else if shakes.feed(vYaw, other: vPitch, at: t) {
            logged(.poop, at: t)
        }
    }

    private func logged(_ type: BathroomType, at t: TimeInterval) {
        quietUntil = t + 2
        nods = SwingCounter()
        shakes = SwingCounter()
        LiveLog.bathroom(type, lockScreen: UIApplication.shared.applicationState != .active, alwaysSay: true)
    }

    /// Counts fast swings on one axis, each the opposite way of the last.
    private struct SwingCounter {
        /// Radians per second for a swing to count. A deliberate nod is well over this; walking bob is well under.
        let fast = 1.8
        var inSwing = false
        var count = 0
        var lastSign = 0.0
        var lastAt: TimeInterval = 0
        var firstAt: TimeInterval = 0

        /// True when the fourth swing lands: two nods (or two shakes).
        mutating func feed(_ v: Double, other: Double, at t: TimeInterval) -> Bool {
            if inSwing {
                if abs(v) < fast * 0.4 { inSwing = false }
                return false
            }
            // Mostly on this axis, and fast.
            guard abs(v) > fast, abs(v) > abs(other) * 1.5 else { return false }
            inSwing = true
            let sign: Double = v > 0 ? 1 : -1
            // Too slow after the last swing, or the same way again: start over from this one.
            if count > 0, sign == lastSign || t - lastAt > 0.7 || t - firstAt > 2.2 {
                count = 0
            }
            if count == 0 { firstAt = t }
            count += 1
            lastSign = sign
            lastAt = t
            if count >= 4 {
                count = 0
                return true
            }
            return false
        }
    }
}
