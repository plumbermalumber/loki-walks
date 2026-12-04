import Foundation
import WatchConnectivity

/// Says a line out loud from the watch, through whatever you're listening on:
/// if AirPods or headphones are playing on the iPhone, the iPhone says it there.
/// Otherwise the watch says it.
enum Announcer {
    static func say(_ text: String, enabled: Bool) {
        guard enabled, !text.isEmpty else { return }
        guard WCSession.isSupported() else { Voice.say(text); return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { Voice.say(text); return }
        let gate = Once()
        let once: (@escaping () -> Void) -> Void = { gate.run($0) }
        session.sendMessage([SyncKeys.speak: text], replyHandler: { reply in
            once { if (reply["spoke"] as? Bool) != true { Voice.say(text) } }
        }, errorHandler: { _ in
            once { Voice.say(text) }
        })
        // If the iPhone is slow to answer, don't leave the moment silent.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { once { Voice.say(text) } }
    }

    /// Makes sure the line is said only once, whichever answer comes first.
    private final class Once {
        private let lock = NSLock()
        private var done = false
        func run(_ action: () -> Void) {
            lock.lock()
            let first = !done
            done = true
            lock.unlock()
            if first { action() }
        }
    }
}
