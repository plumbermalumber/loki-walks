import AppIntents
import Foundation

/// The Pee and Poop buttons on the lock screen and Dynamic Island during a walk.
/// The system runs this inside the LOKI app (in the background), which sets `handler` at launch.
struct LiveBathroomIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Log a pee or poop from the lock screen"
    static var isDiscoverable: Bool = false
    static var openAppWhenRun: Bool = false

    /// "pee" or "poop".
    @Parameter(title: "Type")
    var type: String

    init() {}
    init(type: String) { self.type = type }

    /// Set by the app. Nil inside the widget extension, where nothing should happen.
    nonisolated(unsafe) static var handler: (@MainActor (String) -> Void)?

    @MainActor
    func perform() async throws -> some IntentResult {
        if let handler = Self.handler {
            handler(type)
        } else {
            // Not inside the app: save it for the app to pick up when it opens.
            let item = WidgetBridge.Queued(kind: type)
            WidgetBridge.optimistic(item)
            WidgetBridge.enqueue(item)
        }
        return .result()
    }
}
