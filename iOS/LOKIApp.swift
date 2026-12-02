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

/// Each tab: swipe left or right anywhere to move to the next tab, and when a tab opens
/// it rises toward you, like lifting the lid off a box. Off with Reduce Motion.
struct TabPage: ViewModifier {
    let index: Int
    @Binding var selection: Int
    let count: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppTheme.calmKey) private var calm = false
    @State private var opened = true

    func body(content: Content) -> some View {
        content
            .scaleEffect(opened ? 1 : 0.94, anchor: .bottom)
            .rotation3DEffect(.degrees(opened ? 0 : 10), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.5)
            .opacity(opened ? 1 : 0.4)
            .simultaneousGesture(
                DragGesture(minimumDistance: 40)
                    .onEnded { value in
                        let dx = value.translation.width, dy = value.translation.height
                        // Only clearly sideways swipes that don't start at the very left edge (that's "back").
                        guard abs(dx) > 90, abs(dx) > abs(dy) * 2, value.startLocation.x > 30 else { return }
                        let next = selection + (dx < 0 ? 1 : -1)
                        if (0..<count).contains(next) { selection = next }
                    }
            )
            .onChange(of: selection) { old, new in
                guard new == index, old != index, !reduceMotion, !calm else { return }
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { opened = false }
                DispatchQueue.main.async {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { opened = true }
                }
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
