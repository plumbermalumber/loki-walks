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
    /// One dry line for this walk, like "Reading the neighborhood news."
    var tagline: String = ""

    /// A line picked at random when the walk starts.
    static func tagline(for kind: String) -> String {
        let lines: [String]
        switch kind {
        case "jog":
            lines = ["Zoomies, but organized.", "Outrunning the mail carrier.", "Tongue out, ears back.",
                     "Cardio for two.", "Faster than the squirrel. Almost."]
        case "play":
            lines = ["Fetch. Repeat. Fetch.", "The ball is the meaning of life.", "Chaos, lovingly logged.",
                     "Tug of war champion, warming up.", "Zero chill detected."]
        default:
            lines = ["Reading the neighborhood news.", "Sniffing every blade of grass.", "Professional hydrant inspector.",
                     "Slow walk, good smells.", "Leash-powered adventure.", "Checking pee-mail."]
        }
        return lines.randomElement() ?? ""
    }
}
