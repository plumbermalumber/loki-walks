import Foundation

/// Fresh funny lines for the watch pages, written by the on-device AI about once a day.
/// Only when AI helpers are on (and this is on, which it is by default). Runs on this iPhone,
/// nothing is uploaded. The built-in lines always stay in the mix.
enum FunnyLines {
    /// "Fresh funny lines" in Settings, under AI helpers. On by default once AI is on.
    static let key = "ai.funnyLines"
    private static let storeKey = "ai.funnyLines.saved"
    private static let lastKey = "ai.funnyLines.last"
    /// Keeps the newest lines per page, so they keep changing over time.
    private static let keep = 24

    static var isOn: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    /// The AI lines to send to the watch, or nil when AI or this setting is off.
    static var saved: [String: [String]]? {
        guard isOn, LocalAI.isEnabled else { return nil }
        let store = load()
        return store.isEmpty ? nil : store
    }

    private static func load() -> [String: [String]] {
        guard let data = UserDefaults.standard.data(forKey: storeKey),
              let store = try? JSONDecoder().decode([String: [String]].self, from: data) else { return [:] }
        return store
    }

    /// Writes a few new lines per page if it's been a day. Quietly does nothing otherwise.
    @MainActor
    static func refreshIfDue() async {
        guard isOn, LocalAI.isReady else { return }
        let now = Date().timeIntervalSince1970
        guard now - UserDefaults.standard.double(forKey: lastKey) > 20 * 3600 else { return }
        UserDefaults.standard.set(now, forKey: lastKey)
        var store = load()
        for (page, topic) in Taglines.topics {
            guard let fresh = try? await LocalAI.funnyLines(about: topic, examples: Taglines.builtIn[page] ?? []) else { continue }
            let old = store[page] ?? []
            let builtIn = Taglines.builtIn[page] ?? []
            var list = old + fresh.filter { !old.contains($0) && !builtIn.contains($0) }
            if list.count > keep { list = Array(list.suffix(keep)) }
            store[page] = list
        }
        if let data = try? JSONEncoder().encode(store) { UserDefaults.standard.set(data, forKey: storeKey) }
        PhoneSync.shared.pushSnapshot()
    }
}
