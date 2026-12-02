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
                // Opening an invite link joins the household.
                .onOpenURL { url in
                    Task { await HouseholdSync.shared.join(url, name: UserDefaults.standard.string(forKey: "walkerName") ?? "") }
                }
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
            Task { await HouseholdSync.shared.syncNow() }
        }
    }
}

/// Remembers which dog the phone is showing.
enum Selection {
    static let key = "selectedDogID"
}

struct RootView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @State private var tab = 0
    private let tabCount = 4

    var body: some View {
        if dogs.isEmpty {
            WelcomeView()
        } else {
            TabView(selection: $tab) {
                TodayView()
                    .modifier(TabPage(index: 0, selection: $tab, count: tabCount))
                    .tabItem { Label("Today", systemImage: "sun.max") }
                    .tag(0)
                RewardsView()
                    .modifier(TabPage(index: 1, selection: $tab, count: tabCount))
                    .tabItem { Label("Rewards", systemImage: "medal") }
                    .tag(1)
                DogsView()
                    .modifier(TabPage(index: 2, selection: $tab, count: tabCount))
                    .tabItem { Label("Dogs", systemImage: "pawprint") }
                    .tag(2)
                VetView()
                    .modifier(TabPage(index: 3, selection: $tab, count: tabCount))
                    .tabItem { Label("Share", systemImage: "square.and.arrow.up") }
                    .tag(3)
            }
            // On iOS 26 and later, the tab bar shrinks while scrolling down and returns on the way up, like Safari.
            .modifier(MinimizeTabBarOnScroll())
            .sensoryFeedback(.selection, trigger: tab)
        }
    }
}

/// Each tab: swipe left or right anywhere to move to the next tab. No transition effect.
struct TabPage: ViewModifier {
    let index: Int
    @Binding var selection: Int
    let count: Int

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(
                DragGesture(minimumDistance: 40)
                    .onEnded { value in
                        let dx = value.translation.width, dy = value.translation.height
                        // Only clearly sideways swipes that don't start at the very left edge (that's "back").
                        guard abs(dx) > 90, abs(dx) > abs(dy) * 2, value.startLocation.x > 30 else { return }
                        let next = selection + (dx < 0 ? 1 : -1)
                        if (0..<count).contains(next) {
                            var instant = Transaction()
                            instant.disablesAnimations = true
                            withTransaction(instant) { selection = next }
                        }
                    }
            )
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
