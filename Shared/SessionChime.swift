import Foundation

/// A soft "that's enough" chime during walks, jogs and play. Set on the iPhone and sent to the watch.
/// Sound and vibration follow each device's own settings: the iPhone's Sounds & Haptics and silent
/// switch, and the watch's silent mode.
struct ChimeSettings: Codable, Equatable {
    /// Minutes until the chime. 0 means off.
    var minutes: Int = 0
    /// Chime again every `minutes`, or only once.
    var repeats: Bool = false
    var sound: Bool = true
    var vibrate: Bool = true
    var walks: Bool = true
    var jogs: Bool = true
    var play: Bool = true
    /// Say logs and timer reminders out loud. Optional so settings saved by older builds still load.
    var voice: Bool?

    /// The voice picked on the iPhone, by name ("Ava"), so the watch can use the same one if it has it.
    var voiceName: String?

    /// On unless turned off.
    var speaks: Bool { voice ?? true }

    static let key = "chime.settings"
    static let presets = [5, 10, 15, 20, 30, 45, 60]

    var isOn: Bool { minutes > 0 && (sound || vibrate || speaks) }

    func applies(to kind: ActivityKind) -> Bool {
        guard isOn else { return false }
        switch kind {
        case .walk: return walks
        case .jog: return jogs
        case .play: return play
        case .bathroom: return false
        }
    }

    /// Seconds of active time at which the chime plays, up to `limit`.
    func marks(upTo limit: TimeInterval = 4 * 3600) -> [TimeInterval] {
        guard minutes > 0 else { return [] }
        let step = TimeInterval(minutes * 60)
        guard repeats else { return [step] }
        return Array(stride(from: step, through: limit, by: step))
    }

    var summary: String {
        guard isOn else { return "Off" }
        return repeats ? "Every \(minutes) min" : "After \(minutes) min"
    }

    static func load() -> ChimeSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode(ChimeSettings.self, from: data) else { return ChimeSettings() }
        return value
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    /// What gets said out loud at a timer mark: short, so it fits between steps.
    static func spoken(minutes: Int, kind: ActivityKind, dog: String) -> String {
        let who = dog.isEmpty ? "your dog" : dog
        switch kind {
        case .play:
            return ["\(minutes) minutes of play. Water break for \(who)?",
                    "\(minutes) minutes of play. The ball needs a rest too.",
                    "\(minutes) minutes of play. Zoomies level: high."].randomElement()!
        case .jog:
            return ["\(minutes) minute jog. Check on \(who).",
                    "\(minutes) minutes jogging. Tongue status: out."].randomElement()!
        default:
            return ["\(minutes) minute walk. Turn for home when \(who) agrees.",
                    "\(minutes) minutes out. Every tree has been informed.",
                    "\(minutes) minute walk warning. Snack negotiations begin."].randomElement()!
        }
    }

    /// What the chime says, kept light.
    static func line(minutes: Int, kind: ActivityKind, dog: String) -> String {
        let who = dog.isEmpty ? "your dog" : dog
        switch kind {
        case .play: return "\(minutes) min of play. \(who) may want a water break."
        case .jog: return "\(minutes) min jogging. Nice pace. Time to check in on \(who)."
        default: return "\(minutes) min out. Turn for home whenever \(who) agrees."
        }
    }
}
