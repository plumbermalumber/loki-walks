import ActivityKit
import Foundation

/// What the lock screen and Dynamic Island show while a walk, jog or play
/// session is running on the iPhone. Shared by the app and the widget extension.
struct LokiWalkAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Already formatted, like "1.48 mi". Empty for play.
        var distanceText: String
        /// True while the walk is paused on the watch.
        var paused: Bool = false
        /// Pees and poops logged on this walk, shown on the lock screen buttons.
        var pees: Int = 0
        var poops: Int = 0
        /// "Pee logged" for a few seconds after a lock screen button is tapped, so you know it worked.
        var lastLogged: String = ""
    }

    var kindTitle: String
    var symbol: String
    /// "walk", "jog" or "play", used to pick the color.
    var kind: String
    var dogName: String
    var start: Date
}
