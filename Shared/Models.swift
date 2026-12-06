import Foundation

/// The four things LOKI tracks.
enum ActivityKind: String, Codable, CaseIterable, Identifiable {
    case walk, jog, play, bathroom

    var id: String { rawValue }

    /// The name shown everywhere: the user's own name for it if they set one, else the standard one.
    var title: String { CustomNames.name(for: self) ?? standardTitle }

    var standardTitle: String {
        switch self {
        case .walk: return "Walk"
        case .jog: return "Jog"
        case .play: return "Play"
        case .bathroom: return "Pee & Poop"
        }
    }

    var tagline: String {
        switch self {
        case .walk: return "Sniff stops welcome"
        case .jog: return "Zoomies, but organized"
        case .play: return "Fetch, tug, general chaos"
        case .bathroom: return "Log the business"
        }
    }

    var symbol: String {
        switch self {
        case .walk: return "figure.walk"
        case .jog: return "figure.run"
        case .play: return "tennisball.fill"
        case .bathroom: return "drop.fill"
        }
    }

    /// Walk and jog use GPS distance. Play is time only.
    var tracksDistance: Bool { self == .walk || self == .jog }

    /// Bathroom is a one-tap log, everything else is a timed session.
    var isTimed: Bool { self != .bathroom }
}

enum BathroomType: String, Codable, CaseIterable, Identifiable {
    case pee, poop
    var id: String { rawValue }
    var title: String { self == .pee ? "Pee" : "Poop" }
}

enum ActivitySource: String, Codable {
    case watch, phone, workoutApp, manual

    var label: String {
        switch self {
        case .watch: return "Apple Watch"
        case .phone: return "iPhone"
        case .workoutApp: return "Workout app"
        case .manual: return "Added by hand"
        }
    }
}

enum DogSize: String, Codable, CaseIterable, Identifiable {
    case small, medium, large, giant
    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var weightHint: String {
        switch self {
        case .small: return "Under 20 lb"
        case .medium: return "20 to 50 lb"
        case .large: return "50 to 90 lb"
        case .giant: return "Over 90 lb"
        }
    }
}

/// The small slice of a dog the watch needs.
struct DogInfo: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var goalMinutes: Int
    /// For the birthday badge. Optional so older saved data still loads.
    var birthday: Date? = nil
}

/// One logged activity. This is what travels between watch and phone.
struct ActivityRecord: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var dogIDs: [UUID]
    var kind: ActivityKind
    var start: Date
    var end: Date
    /// Time actually spent moving, with pauses removed.
    var activeSeconds: Double
    var distanceMeters: Double = 0
    var bathroom: BathroomType? = nil
    var source: ActivitySource
    var walker: String? = nil
    /// Optional free-text note, like "tug of war". Added on the iPhone.
    var note: String? = nil

    var miles: Double { distanceMeters / 1609.344 }
    var minutes: Int { Int((activeSeconds / 60).rounded()) }
}

/// Numbers the watch shows without needing the full history.
struct DogStats: Codable, Hashable {
    var asOf: Date
    var todayMinutes: Int
    var goalMinutes: Int
    /// Days in a row the goal was met, not counting today.
    var streakBeforeToday: Int
    var totalMiles: Double
    var earned: [Badge]

    // Counts the watch needs to judge badges on its own. Optional so older saved data still loads.
    var walkCount: Int? = nil
    var jogCount: Int? = nil
    var playCount: Int? = nil
    var bathroomCount: Int? = nil
    var todayWalks: Int? = nil
    var walkedYesterday: Bool? = nil

    /// Rolls the numbers forward if the watch has not heard from the phone since an earlier day.
    func current(now: Date = .now, calendar: Calendar = .current) -> DogStats {
        if calendar.isDate(asOf, inSameDayAs: now) { return self }
        var next = self
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        if calendar.isDate(asOf, inSameDayAs: yesterday) {
            next.streakBeforeToday = todayMinutes >= goalMinutes ? streakBeforeToday + 1 : 0
            next.walkedYesterday = (todayWalks ?? 0) > 0
        } else {
            next.streakBeforeToday = 0
            next.walkedYesterday = false
        }
        next.todayMinutes = 0
        next.todayWalks = 0
        next.asOf = now
        return next
    }

    /// Updates the counts after a new record, so the next badge check is right.
    mutating func add(_ record: ActivityRecord, newBadges: [Badge]) {
        switch record.kind {
        case .walk: walkCount = (walkCount ?? 0) + 1; todayWalks = (todayWalks ?? 0) + 1
        case .jog: jogCount = (jogCount ?? 0) + 1
        case .play: playCount = (playCount ?? 0) + 1
        case .bathroom: bathroomCount = (bathroomCount ?? 0) + 1
        }
        if record.kind.isTimed { todayMinutes += record.minutes }
        totalMiles += record.miles
        earned.append(contentsOf: newBadges.filter { !earned.contains($0) })
    }
}

/// What the phone sends the watch.
struct WatchSnapshot: Codable {
    var dogs: [DogInfo]
    /// Keyed by dog id string.
    var stats: [String: DogStats]
    /// Kilometers instead of miles. Optional so older saved snapshots still load.
    var metric: Bool? = nil
    /// The activity timer chime, set on the iPhone.
    var chime: ChimeSettings? = nil
    /// The user's own activity names, set on the iPhone.
    var names: [String: String]? = nil
    /// The iPhone's color theme, so the watch matches.
    var theme: String? = nil
    /// The order of the watch's screens, set on the iPhone. Raw values of WatchScreen.
    var watchOrder: [String]? = nil
    /// Fresh funny lines for the watch pages, written on the iPhone by on-device AI (when on).
    var taglines: [String: [String]]? = nil

    static let empty = WatchSnapshot(dogs: [], stats: [:])
}

/// Sent from the watch to the iPhone while a session runs on the watch,
/// so the iPhone can show it on the lock screen as a Live Activity.
struct MirrorUpdate: Codable {
    var kind: ActivityKind
    var start: Date
    var dogName: String
    var distanceMeters: Double
    var metric: Bool
    var paused: Bool
    /// The watch's last word: the walk is over. Optional so older builds still decode.
    var ended: Bool?
    /// Who's on the walk, so pees and poops logged on the iPhone count for the right dogs.
    var dogIDs: [UUID]? = nil
}

/// Sent from the iPhone to the watch during a walk running on the watch.
struct PhoneCommand: Codable {
    /// End the walk on the watch (the End button on the iPhone's live screen).
    var end: Bool? = nil
    /// A pee or poop was logged on the iPhone (or AirPods): the watch counts it so it doesn't ask later.
    var logged: BathroomType? = nil
    /// The weather where the iPhone is (the same walk), for the watch's walk screen. The watch
    /// can't always look it up itself.
    var weatherC: Double? = nil
    var weatherSymbol: String? = nil
    var weatherName: String? = nil
}

enum SyncKeys {
    static let activity = "activity"
    static let snapshot = "snapshot"
    static let mood = "mood"
    /// A line for the iPhone to say through its AirPods.
    static let speak = "speak"
    /// A rain or storm heads up from the watch, for the iPhone to ring with.
    static let weather = "weather"
    /// The watch asks the iPhone for the weather at [latitude, longitude] when it can't get it itself.
    static let weatherAsk = "weatherAsk"
    /// The background photo, sent as a file to the watch.
    static let background = "background"
    /// The dogs picked on the iPhone for a walk it's starting on the watch.
    static let startDogs = "startDogs"
    /// A walk just started on the watch (a MirrorUpdate), sent straight away so the iPhone's
    /// live screen comes up even when the workout copy for the lock screen is slow to arrive.
    static let walkLive = "walkLive"
    /// A Flick lab recording from the watch (a FlickLabSession), to read and share on the iPhone.
    static let flickLab = "flickLab"
}

/// One Flick lab recording: every fast wrist spin the watch felt, how hard it was, and whether it
/// counted as a flick. Made on the watch, read on the iPhone, so the flick can be tuned on real data.
struct FlickLabSession: Codable, Identifiable {
    struct Spin: Codable {
        /// Seconds after the recording started.
        var at: Double
        /// Peak wrist spin, radians a second.
        var spin: Double
        /// Peak jolt, in g.
        var jolt: Double
        /// How long the spin lasted, seconds.
        var length: Double
        var counted: Bool
    }

    var id = UUID()
    var start: Date
    /// "flicks" (flicking on purpose) or "walking" (no flicks, just moving).
    var mode: String
    var jogging: Bool
    var seconds: Double = 0
    var spins: [Spin] = []
    /// Double flicks it logged, seconds after start.
    var doubles: [Double] = []
    /// Times "Missed it" was tapped, seconds after start.
    var misses: [Double] = []

    /// Plain text to paste in a message.
    var text: String {
        func f(_ v: Double) -> String { String(format: "%.2f", v) }
        var lines = ["LOKI flick lab, \(mode)\(jogging ? " (jog settings)" : ""), \(start.formatted(date: .abbreviated, time: .shortened)), \(Int(seconds)) s",
                     "doubles \(doubles.count), missed taps \(misses.count), spins \(spins.count)",
                     "at  spin  jolt  length  counted"]
        lines += spins.map { "\(f($0.at))  \(f($0.spin))  \(f($0.jolt))  \(f($0.length))  \($0.counted ? "yes" : "no")" }
        if !doubles.isEmpty { lines.append("doubles at: " + doubles.map(f).joined(separator: ", ")) }
        if !misses.isEmpty { lines.append("missed at: " + misses.map(f).joined(separator: ", ")) }
        return lines.joined(separator: "\n")
    }
}

enum JSONCoding {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        // Same order every time, so a record's fingerprint only changes when its content does.
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
