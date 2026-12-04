import ActivityKit
import Foundation

/// Lets you know a lock screen Pee or Poop tap worked: the Live Activity lights up with
/// "Pee logged", the count goes up, and the alert also shows on a paired Apple Watch.
enum LiveFeedback {
    @MainActor
    static func confirm(_ type: BathroomType) {
        let text = type == .pee ? "Pee logged" : "Poop logged"
        for activity in ActivityKit.Activity<LokiWalkAttributes>.activities {
            var state = activity.content.state
            if type == .pee { state.pees += 1 } else { state.poops += 1 }
            state.lastLogged = text
            let count = type == .pee ? state.pees : state.poops
            let body = "\(count) \(type == .pee ? "pee" : "poop")\(count == 1 ? "" : "s") on this \(activity.attributes.kindTitle.lowercased())."
            let alert = AlertConfiguration(title: "\(text) ✓", body: "\(body)", sound: .default)
            let settled = state
            Task {
                await activity.update(ActivityContent(state: settled, staleDate: nil), alertConfiguration: alert)
                try? await Task.sleep(for: .seconds(4))
                var cleared = activity.content.state
                cleared.lastLogged = ""
                await activity.update(ActivityContent(state: cleared, staleDate: nil))
            }
        }
    }
}
