import CoreMotion
import UIKit

/// Optional (Settings, AirPods on walks): during a walk, nod twice to log a pee, shake your head
/// twice to log a poop. Works while music or a podcast plays, because it reads how your head
/// moves, not the AirPods buttons. Needs AirPods Pro, AirPods Max, AirPods (3rd generation)
/// or newer, or Beats with head tracking. LOKI says it back, so you know it worked.
///
/// How it tells a nod from walking: walking bobs your head gently. A nod is a fast swing down
/// and back up. Two nods give at least three fast swings in a row, each the opposite way of the
/// last, within about two seconds, mostly up and down. A shake is the same, side to side.
/// Looking around once (a swing and back) is only two swings, so it doesn't count.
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
    private var lastRoll = 0.0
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
        let roll = motion.attitude.roll
        defer { lastTime = t; lastPitch = pitch; lastYaw = yaw; lastRoll = roll }
        guard let last = lastTime else { return }
        let dt = t - last
        guard dt > 0.005, dt < 0.25 else { return }
        // How fast the head turns, up and down and side to side, in radians per second.
        let vPitch = (pitch - lastPitch) / dt
        var dYaw = yaw - lastYaw
        if dYaw > .pi { dYaw -= 2 * .pi } else if dYaw < -.pi { dYaw += 2 * .pi }
        let vYaw = dYaw / dt
        var dRoll = roll - lastRoll
        if dRoll > .pi { dRoll -= 2 * .pi } else if dRoll < -.pi { dRoll += 2 * .pi }
        let vRoll = dRoll / dt
        // A head shake turns the head side to side, and often tips it a little too. Whichever
        // of the two is bigger counts as the shake.
        let vSide = abs(vYaw) >= abs(vRoll) ? vYaw : vRoll
        guard t >= quietUntil else { return }

        if nods.feed(vPitch, other: vSide, at: t) {
            logged(.pee, at: t)
        } else if shakes.feed(vSide, other: vPitch, at: t) {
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
        /// Radians per second for a swing to count. A deliberate nod is well over this; walking bob is under.
        let fast = 1.3
        var inSwing = false
        var count = 0
        var lastSign = 0.0
        var lastAt: TimeInterval = 0
        var firstAt: TimeInterval = 0

        /// True when the third swing lands: a clear double nod (or shake).
        mutating func feed(_ v: Double, other: Double, at t: TimeInterval) -> Bool {
            if inSwing {
                if abs(v) < fast * 0.4 { inSwing = false }
                return false
            }
            // Mostly on this axis, and fast.
            guard abs(v) > fast, abs(v) > abs(other) * 1.2 else { return false }
            inSwing = true
            let sign: Double = v > 0 ? 1 : -1
            // Too slow after the last swing, or the same way again: start over from this one.
            if count > 0, sign == lastSign || t - lastAt > 0.8 || t - firstAt > 2.5 {
                count = 0
            }
            if count == 0 { firstAt = t }
            count += 1
            lastSign = sign
            lastAt = t
            // Down, up, down (or left, right, left): three quick swings.
            if count >= 3 {
                count = 0
                return true
            }
            return false
        }
    }
}
