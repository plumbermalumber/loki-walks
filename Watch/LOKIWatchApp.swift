import SwiftUI
import HealthKit
import WatchKit

/// Lets the iPhone start a walk on the watch, and picks a walk back up if the app was closed mid-walk.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        WatchModel.shared.activate()
    }

    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        let kind = WorkoutManager.kind(for: workoutConfiguration.activityType)
        DispatchQueue.main.async {
            guard !WatchModel.shared.workout.isActive else { return }
            WatchModel.shared.start(kind)
        }
    }

    func handleActiveWorkoutRecovery() {
        WatchModel.shared.workout.recover()
    }
}

@main
struct LOKIWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var delegate
    @State private var model = WatchModel.shared

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(model)
                .task {
                    // A moment after opening, once the screen has settled, so the sheet stays put.
                    try? await Task.sleep(for: .seconds(1))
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
            } else if model.wrapping {
                // The moment between End and the summary: just the glow, no flash of the home pages.
                GlowBackground(colors: [AppTheme.currentAccent, .clear, .clear], strength: 1.0)
                    .overlay { ProgressView() }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if let summary = model.summary {
                SummaryView(summary: summary)
                    .transition(.opacity)
            } else if let record = model.pottyAsk {
                PottyAskView(record: record)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                CarouselView()
                    .transition(.opacity)
            }
        }
        .overlay { ToastView() }
        .animation(.easeInOut(duration: 0.35), value: model.workout.isActive)
        .animation(.easeInOut(duration: 0.35), value: model.summary == nil)
        .animation(.easeInOut(duration: 0.35), value: model.wrapping)
        .animation(.easeInOut(duration: 0.35), value: model.pottyAsk == nil)
    }
}
