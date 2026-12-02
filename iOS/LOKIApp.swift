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
    @State private var swipe = TabSwipe()
    private let tabCount = 4

    var body: some View {
        if dogs.isEmpty {
            WelcomeView()
        } else {
            TabView(selection: $tab) {
                TodayView()
                    .modifier(TabPage(index: 0, selection: $tab, count: tabCount, swipe: swipe))
                    .tabItem { Label("Today", systemImage: "sun.max") }
                    .tag(0)
                RewardsView()
                    .modifier(TabPage(index: 1, selection: $tab, count: tabCount, swipe: swipe))
                    .tabItem { Label("Rewards", systemImage: "medal") }
                    .tag(1)
                DogsView()
                    .modifier(TabPage(index: 2, selection: $tab, count: tabCount, swipe: swipe))
                    .tabItem { Label("Dogs", systemImage: "pawprint") }
                    .tag(2)
                VetView()
                    .modifier(TabPage(index: 3, selection: $tab, count: tabCount, swipe: swipe))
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
/// Swipe left or right anywhere to change tabs, like Safari's back and forward swipe:
/// the page follows your finger, then slides away and the next one slides in.
@Observable
final class TabSwipe {
    var offset: CGFloat = 0
}

/// Places that use sideways swipes themselves (like swipe to delete), so tab swiping leaves them alone.
enum NoTabSwipeZones {
    static var frames: [UUID: CGRect] = [:]
    static func contains(_ point: CGPoint) -> Bool { frames.values.contains { $0.contains(point) } }
}

extension View {
    /// Marks this view as a place where a sideways swipe belongs to the view, not the tabs.
    func noTabSwipe() -> some View { modifier(NoTabSwipeZone()) }
}

private struct NoTabSwipeZone: ViewModifier {
    @State private var id = UUID()
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { NoTabSwipeZones.frames[id] = $0 }
            .onDisappear { NoTabSwipeZones.frames[id] = nil }
    }
}

struct TabPage: ViewModifier {
    let index: Int
    @Binding var selection: Int
    let count: Int
    let swipe: TabSwipe

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var width: CGFloat = 390
    /// nil until the drag shows which way it's going; true once it's a tab swipe.
    @State private var tracking: Bool?
    @GestureState private var dragging = false

    private var isCurrent: Bool { selection == index }
    private var progress: CGFloat { min(abs(swipe.offset) / max(width, 1), 1) }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .scaleEffect(isCurrent ? 1 - progress * 0.06 : 1)
            .offset(x: isCurrent ? swipe.offset : 0)
            .shadow(color: .black.opacity(isCurrent && swipe.offset != 0 ? 0.5 : 0), radius: 24)
            .onChange(of: dragging) { _, now in if !now { cancelled() } }
            .simultaneousGesture(
                DragGesture(minimumDistance: 14, coordinateSpace: .global)
                    .updating($dragging) { _, state, _ in state = true }
                    .onChanged { value in
                        let dx = value.translation.width, dy = value.translation.height
                        if tracking == nil {
                            // A clearly sideways drag that doesn't start at the very left edge (that's "back")
                            // or on something that swipes itself.
                            tracking = abs(dx) > abs(dy) * 1.5
                                && value.startLocation.x > 30
                                && !NoTabSwipeZones.contains(value.startLocation)
                        }
                        guard tracking == true, !reduceMotion else { return }
                        let next = selection + (dx < 0 ? 1 : -1)
                        // No page that way: a little rubber band, like Safari.
                        swipe.offset = (0..<count).contains(next) ? dx : dx * 0.2
                    }
                    .onEnded { value in
                        defer { tracking = nil }
                        guard tracking == true else { return }
                        let dx = value.translation.width
                        let flung = value.predictedEndTranslation.width
                        let next = selection + (dx < 0 ? 1 : -1)
                        let goes = (0..<count).contains(next) && (abs(dx) > width * 0.3 || abs(flung) > width * 0.6)
                        guard goes else {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { swipe.offset = 0 }
                            return
                        }
                        let direction: CGFloat = dx < 0 ? -1 : 1
                        if reduceMotion {
                            swipe.offset = 0
                            switchTo(next)
                            return
                        }
                        withAnimation(.easeIn(duration: 0.16)) { swipe.offset = direction * width }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                            // The new page starts just off to the other side and glides in.
                            var instant = Transaction()
                            instant.disablesAnimations = true
                            withTransaction(instant) {
                                swipe.offset = -direction * width * 0.35
                                selection = next
                            }
                            DispatchQueue.main.async {
                                withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { swipe.offset = 0 }
                            }
                        }
                    }
            )
    }

    private func cancelled() {
        // The system took the touch (say, a scroll): put the page back.
        // Checked a moment later, so a normal finish (onEnded) always goes first.
        DispatchQueue.main.async {
            guard tracking == true else { return }
            tracking = nil
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { swipe.offset = 0 }
        }
    }

    private func switchTo(_ next: Int) {
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { selection = next }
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
