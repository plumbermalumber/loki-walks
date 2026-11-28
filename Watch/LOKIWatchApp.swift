import SwiftUI

@main
struct LOKIWatchApp: App {
    @State private var model = WatchModel()

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(model)
                .task {
                    model.activate()
                    await model.workout.requestAuthorization()
                }
        }
    }
}

struct WatchRootView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        Group {
            if model.workout.isActive {
                ActiveSessionView()
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if let summary = model.summary {
                SummaryView(summary: summary)
                    .transition(.opacity)
            } else {
                CarouselView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: model.workout.isActive)
        .animation(.easeInOut(duration: 0.35), value: model.summary == nil)
    }
}
