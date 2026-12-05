import Foundation

/// Who usually comes along. With more than one dog, most people take them all out together,
/// so LOKI starts with everyone. After that it remembers whoever came last time, so a household
/// that walks one dog at a time gets that instead, without a setting to find.
enum Pack {
    static let key = "pack.lastGroup"

    /// The dogs to pick when a walk starts, from the dogs that exist now.
    static func usual(from all: [UUID]) -> [UUID] {
        let last = Set((UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(UUID.init(uuidString:)))
        let still = all.filter { last.contains($0) }
        return still.isEmpty ? all : still
    }

    static func remember(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: key)
    }
}

/// Dog names joined so they fit: "Loki", "Loki & Benny", "Loki, Benny & Charles".
/// Four or more would crowd a watch screen, so it's the first two and a count: "Loki, Benny +2".
enum DogNames {
    static let maxShown = 3

    static func label(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]) & \(names[1])"
        case 3: return "\(names[0]), \(names[1]) & \(names[2])"
        default: return "\(names[0]), \(names[1]) +\(names.count - 2)"
        }
    }

    /// For speech, where every name fits: "Loki, Benny and Charles".
    static func spoken(_ names: [String]) -> String {
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }
}

/// The user's own names for the four activities, like "Sniffari" for Walk or "Zoomies" for Play.
/// Set on the iPhone (Settings, Make it yours), sent to the watch, and used everywhere the
/// activity's name shows. Empty means the standard name.
enum CustomNames {
    static let key = "custom.activityNames"
    static let maxLength = 14

    private static var defaults: UserDefaults {
        #if os(iOS)
        return UserDefaults(suiteName: "group.com.plumbermalumber.lokiwalks") ?? .standard
        #else
        return .standard
        #endif
    }

    static var all: [String: String] {
        get { defaults.dictionary(forKey: key) as? [String: String] ?? [:] }
        set {
            let clean = newValue.compactMapValues { value -> String? in
                let trimmed = String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
                return trimmed.isEmpty ? nil : trimmed
            }
            defaults.set(clean, forKey: key)
        }
    }

    static func name(for kind: ActivityKind) -> String? { all[kind.rawValue] }

    static func set(_ name: String, for kind: ActivityKind) {
        var names = all
        names[kind.rawValue] = name
        all = names
    }
}
