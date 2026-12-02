import SwiftUI
import UIKit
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
            // Tapping a tab mid-swipe puts everything straight.
            .onChange(of: tab) { _, _ in if !swipe.busy { swipe.offset = 0 } }
        }
    }
}

/// Swipe left or right anywhere to change tabs, like Safari's back and forward swipe:
/// the page follows your finger, then slides away and the next one slides in.
@Observable
final class TabSwipe {
    /// Settings switch, in Accessibility: "Swipe between tabs".
    static let enabledKey = "a11y.tabSwipe"

    var offset: CGFloat = 0
    /// True while a page is sliding away or in, so a second swipe can't tangle with it.
    var busy = false
    /// The last time a finger moved the page. If moves stop arriving and nobody let go
    /// (iOS sometimes swallows the end of a touch), the page goes back on its own.
    @ObservationIgnored var lastMove = Date.distantPast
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
    @AppStorage(TabSwipe.enabledKey) private var swipeEnabled = true
    @State private var width: CGFloat = 390

    private var isCurrent: Bool { selection == index }
    private var progress: CGFloat { min(abs(swipe.offset) / max(width, 1), 1) }

    func body(content: Content) -> some View {
        let page = content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .scaleEffect(isCurrent ? 1 - progress * 0.06 : 1)
            .offset(x: isCurrent ? swipe.offset : 0)
            .shadow(color: .black.opacity(isCurrent && swipe.offset != 0 ? 0.5 : 0), radius: 24)
            // Never leave a page parked off to the side.
            .onAppear { if !swipe.busy { swipe.offset = 0 } }
        if #available(iOS 18.0, *) {
            // A UIKit pan always reports when it ends or is interrupted, so the page can't get stuck.
            page.gesture(TabPan(changed: changed, ended: ended, cancelled: snapBack))
        } else {
            page.simultaneousGesture(
                DragGesture(minimumDistance: 40, coordinateSpace: .global)
                    .onEnded { value in
                        let dx = value.translation.width, dy = value.translation.height
                        guard swipeEnabled, abs(dx) > 90, abs(dx) > abs(dy) * 2, value.startLocation.x > 30,
                              !NoTabSwipeZones.contains(value.startLocation) else { return }
                        let next = selection + (dx < 0 ? 1 : -1)
                        if (0..<count).contains(next) { switchTo(next) }
                    }
            )
        }
    }

    private func changed(_ dx: CGFloat) {
        guard swipeEnabled, !swipe.busy, !reduceMotion else { return }
        let next = selection + (dx < 0 ? 1 : -1)
        // No page that way: a little rubber band, like Safari.
        swipe.offset = (0..<count).contains(next) ? dx : dx * 0.2
        let stamp = Date()
        swipe.lastMove = stamp
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            // Watchdog: no news for a while and still parked off to the side? Put it back.
            guard swipe.lastMove == stamp, !swipe.busy, swipe.offset != 0 else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { swipe.offset = 0 }
        }
    }

    private func ended(_ dx: CGFloat, _ velocity: CGFloat) {
        swipe.lastMove = .distantPast
        guard swipeEnabled, !swipe.busy else { return }
        let next = selection + (dx < 0 ? 1 : -1)
        let goes = (0..<count).contains(next) && (abs(dx) > width * 0.3 || (abs(velocity) > 600 && velocity.sign == dx.sign))
        guard goes else { snapBack(); return }
        if reduceMotion {
            swipe.offset = 0
            switchTo(next)
            return
        }
        let direction: CGFloat = dx < 0 ? -1 : 1
        swipe.busy = true
        // Safety net: never stay locked, even if an animation is interrupted.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            guard swipe.busy else { return }
            swipe.busy = false
            withAnimation(.snappy) { swipe.offset = 0 }
        }
        withAnimation(.easeIn(duration: 0.16)) {
            swipe.offset = direction * width
        } completion: {
            // The new page starts just off to the other side and glides in.
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                swipe.offset = -direction * width * 0.35
                selection = next
            }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                swipe.offset = 0
            } completion: {
                swipe.busy = false
                swipe.offset = 0
            }
        }
    }

    private func snapBack() {
        guard !swipe.busy else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { swipe.offset = 0 }
    }

    private func switchTo(_ next: Int) {
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { selection = next }
    }
}

/// A sideways pan that only starts for clearly sideways drags, away from the left edge
/// (that's "back") and away from rows that swipe themselves.
@available(iOS 18.0, *)
struct TabPan: UIGestureRecognizerRepresentable {
    var changed: (CGFloat) -> Void
    var ended: (CGFloat, CGFloat) -> Void
    var cancelled: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: nil)
            let start = CGPoint(x: pan.location(in: nil).x - pan.translation(in: nil).x,
                                y: pan.location(in: nil).y - pan.translation(in: nil).y)
            return abs(velocity.x) > abs(velocity.y) * 1.5
                && start.x > 30
                && !NoTabSwipeZones.contains(start)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        pan.maximumNumberOfTouches = 1
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let dx = recognizer.translation(in: nil).x
        switch recognizer.state {
        case .changed: changed(dx)
        case .ended: ended(dx, recognizer.velocity(in: nil).x)
        case .cancelled, .failed: cancelled()
        default: break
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
