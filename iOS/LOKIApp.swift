import SwiftUI
import SwiftData

@main
struct LOKIApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var importer = WorkoutImporter()

    init() {
        PhoneSync.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(importer)
                .preferredColorScheme(.dark)
                .tint(.lokiMint)
                .task {
                    await Reminders.askOnce()
                    await importer.requestAccess()
                    await importer.refresh()
                }
        }
        .modelContainer(DataController.shared.container)
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            PhoneSync.shared.pushSnapshot()
            Reminders.reschedule()
            Task { await importer.refresh() }
        }
    }
}

/// Remembers which dog the phone is showing.
enum Selection {
    static let key = "selectedDogID"
}

struct RootView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]

    var body: some View {
        if dogs.isEmpty {
            WelcomeView()
        } else {
            TabView {
                TodayView()
                    .tabItem { Label("Today", systemImage: "sun.max") }
                RewardsView()
                    .tabItem { Label("Rewards", systemImage: "medal") }
                DogsView()
                    .tabItem { Label("Dogs", systemImage: "pawprint") }
                VetView()
                    .tabItem { Label("Share", systemImage: "square.and.arrow.up") }
            }
            // On iOS 26 and later, the tab bar shrinks while scrolling down and returns on the way up, like Safari.
            .modifier(MinimizeTabBarOnScroll())
        }
    }
}

/// Picks the selected dog, falling back to the first one.
func currentDog(_ dogs: [Dog], selectedID: String) -> Dog? {
    dogs.first { $0.id.uuidString == selectedID } ?? dogs.first
}

struct MinimizeTabBarOnScroll: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
        }
    }
}
