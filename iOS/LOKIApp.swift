import SwiftUI
import UIKit
import SwiftData

@main
struct LOKIApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var importer = WorkoutImporter()
    @State private var showingSplash = true
    /// An invite or pass link waiting for a yes. Links never join anything on their own.
    @State private var pendingInvite: URL?
    /// Buttons, switches and the Apple tab bar follow the theme.
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue

    init() {
        PhoneSync.shared.activate()
        ChimeNotifier.shared.activate()
        // Pee and Poop buttons on the lock screen during a walk.
        LiveBathroomIntent.handler = { raw in
            let type: BathroomType = raw == "poop" ? .poop : .pee
            // Counts for the dogs on the walk, with a banner, a buzz on the watch, and a check mark
            // on the lock screen, so you know it worked.
            LiveLog.bathroom(type, lockScreen: true)
        }
        // Mood buttons on the Home Screen widget.
        WidgetMoodIntent.handler = { raw in
            guard let mood = DogMood(rawValue: raw) else { return }
            DataController.shared.logMood(mood, dogIDs: DataController.shared.defaultDogIDs())
        }
        // A walk started on the watch shows on this iPhone's lock screen.
        WatchMirror.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                if showingSplash {
                    SplashView { showingSplash = false }
                        .transition(.identity)
                        .zIndex(1)
                }
            }
                .environment(importer)
                // An invite link asks first. A link can come from anywhere (a web page, a message from
                // a stranger), so it never joins a household or shares anything until you say yes.
                .onOpenURL { url in
                    guard url.scheme == "lokiwalks", url.host == "join" || url.host == "pass" else { return }
                    pendingInvite = url
                }
                .alert(InviteRouter.title(for: pendingInvite), isPresented: Binding(
                    get: { pendingInvite != nil }, set: { if !$0 { pendingInvite = nil } })) {
                    Button(InviteRouter.confirm(for: pendingInvite)) {
                        guard let url = pendingInvite else { return }
                        pendingInvite = nil
                        Task { await InviteRouter.open(url) }
                    }
                    Button("Not now", role: .cancel) { pendingInvite = nil }
                } message: {
                    Text(InviteRouter.message(for: pendingInvite))
                }
                .preferredColorScheme(.dark)
                .tint((AppTheme(rawValue: themeRaw) ?? .loki).accent)
                // Dragging any page puts the keyboard away.
                .scrollDismissesKeyboard(.interactively)
                .task {
                    // Let the splash play smoothly first; the heavier start-up work waits a moment.
                    try? await Task.sleep(for: .seconds(4))
                    await Reminders.askOnce()
                    await importer.requestAccess()
                    await importer.refresh()
                }
                .task {
                    // Household sharing, close to live, without costing battery: while LOKI is on
                    // screen, a tiny "anything new?" check (nothing is sent, no big sync). Every 30
                    // seconds while things are happening, easing off to every 90 seconds when it's
                    // quiet, every 5 minutes in Low Power Mode or while the server's live taps are
                    // coming through (they bring changes right away), and never in the background.
                    // Changes made on this iPhone go out on their own, about 2 seconds after.
                    var wait = 30.0
                    while !Task.isCancelled {
                        let relaxed = ProcessInfo.processInfo.isLowPowerModeEnabled || HouseholdSync.shared.liveConnected
                        try? await Task.sleep(for: .seconds(relaxed ? max(wait, 300) : wait))
                        guard UIApplication.shared.applicationState == .active, HouseholdSync.shared.isSharing else {
                            wait = 30
                            continue
                        }
                        let fresh = await HouseholdSync.shared.pullNow()
                        wait = fresh > 0 ? 30 : min(wait * 2, 90)
                    }
                }
        }
        .modelContainer(DataController.shared.container)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { HouseholdSync.shared.stopLive() }
            guard phase == .active else { return }
            HouseholdSync.shared.startLive()
            WidgetWriter.drainQueue()
            WidgetWriter.refresh()
            PhoneSync.shared.pushSnapshot()
            WatchMirror.shared.appBecameActive()
            Reminders.reschedule()
            // On a fresh launch, wait until the splash is done so it doesn't stutter.
            let wait: Duration = showingSplash ? .seconds(4) : .zero
            Task {
                try? await Task.sleep(for: wait)
                await importer.refresh()
            }
            Task {
                try? await Task.sleep(for: wait + .seconds(8))
                await FunnyLines.refreshIfDue()
            }
            Task {
                try? await Task.sleep(for: wait)
                await HouseholdSync.shared.syncNow()
                await PassSync.shared.syncNow()
            }
        }
    }
}

/// Closes whatever sheet is open over the app, so a full screen page can come up.
enum SheetCloser {
    /// True if something was open (it's closing now, give it a moment).
    @MainActor
    static func closeAll() -> Bool {
        let root = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }
            .first
        guard let root, root.presentedViewController != nil else { return false }
        root.dismiss(animated: true)
        return true
    }
}

/// Remembers which dog the phone is showing.
enum Selection {
    static let key = "selectedDogID"
}

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @State private var tab = 0
    @State private var passes = PassSync.shared
    @State private var household = HouseholdSync.shared
    @State private var watchWalk = WatchMirror.shared
    @State private var tracker = PhoneTracker.shared
    @AppStorage(LocalAI.askedKey) private var askedAboutAI = false
    @State private var showingAIChoice = false
    @AppStorage(LocalAI.enabledKey) private var aiEnabled = false
    @AppStorage(TabBarPrefs.styleKey) private var barStyle = "apple"
    private var tabCount: Int { aiEnabled ? 4 : 3 }
    private var showsWatchWalk: Bool { watchWalk.needsScreen && !tracker.isActive }
    /// The watch walk screen is up. Follows showsWatchWalk, but only once any open sheet
    /// (Settings, a dog's page...) has closed, because iOS can't show it on top of one.
    @State private var watchCoverUp = false

    /// Brings the watch walk screen up or down. If a sheet is open, closes it first.
    private func syncWatchCover(_ show: Bool) {
        guard show else { watchCoverUp = false; return }
        guard !watchCoverUp else { return }
        if SheetCloser.closeAll() {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.7))
                if showsWatchWalk { watchCoverUp = true }
            }
        } else {
            watchCoverUp = true
        }
    }

    private var tabItems: [TabItemInfo] {
        var items = [TabItemInfo(tag: 0, title: "Today", symbol: "sun.max"),
                     TabItemInfo(tag: 1, title: "Dogs", symbol: "pawprint"),
                     TabItemInfo(tag: 2, title: "Share", symbol: "square.and.arrow.up")]
        if aiEnabled { items.append(TabItemInfo(tag: 3, title: "LOKI", symbol: "sparkles")) }
        return items
    }

    var body: some View {
        if dogs.isEmpty {
            WelcomeView()
        } else {
            TabView(selection: $tab) {
                TodayView()
                    .modifier(TabPage(index: 0, selection: $tab, count: tabCount))
                    .tabItem { Label("Today", systemImage: "sun.max") }
                    .tag(0)
                DogsView()
                    .modifier(TabPage(index: 1, selection: $tab, count: tabCount))
                    .tabItem { Label("Dogs", systemImage: "pawprint") }
                    .tag(1)
                VetView()
                    .modifier(TabPage(index: 2, selection: $tab, count: tabCount))
                    .tabItem { Label("Share", systemImage: "square.and.arrow.up") }
                    .tag(2)
                // Ask LOKI, the on-device AI helper. Gone completely when AI is switched off.
                if aiEnabled {
                    LokiChatView()
                        .modifier(TabPage(index: 3, selection: $tab, count: tabCount))
                        .tabItem { Label("LOKI", systemImage: "sparkles") }
                        .tag(3)
                }
            }
            // On iOS 26 and later, the tab bar shrinks while scrolling down and returns on the way up, like Safari.
            .modifier(MinimizeTabBarOnScroll())
            // Or LOKI's own glass bar, picked in Settings, Appearance.
            .overlay(alignment: .bottom) {
                if barStyle == "loki" {
                    LokiTabBar(selection: $tab, items: tabItems)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        // Stays at the bottom behind the keyboard instead of riding up over the
                        // Ask LOKI box and its Send button.
                        .ignoresSafeArea(.keyboard, edges: .bottom)
                }
            }
            .sensoryFeedback(.selection, trigger: tab)
            .onChange(of: aiEnabled) { _, on in if !on && tab == 3 { tab = 0 } }
            // "Biscuit is staying with you" / "Biscuit went home".
            // Asked once: use the optional on-device AI helpers or not.
            .sheet(isPresented: $showingAIChoice) { AIChoiceView() }
            .task {
                guard !askedAboutAI else { return }
                try? await Task.sleep(for: .seconds(1.2))
                showingAIChoice = true
            }
            .alert(passes.notice ?? "", isPresented: Binding(get: { passes.notice != nil }, set: { if !$0 { passes.notice = nil } })) {
                Button("OK") { passes.notice = nil }
            }
            // The other person stopped sharing (or removed this iPhone): their dogs stay or go.
            .alert("Sharing ended", isPresented: Binding(get: { household.endedHousehold != nil },
                                                         set: { if !$0 { household.endedHousehold = nil } })) {
                Button("Remove \(DogNames.label(household.endedHousehold?.names ?? []))", role: .destructive) {
                    if let ended = household.endedHousehold { DataController.shared.removeSharedDogs(from: ended.id) }
                    household.endedHousehold = nil
                }
                Button("Keep them") {
                    if let ended = household.endedHousehold { DataController.shared.keepSharedDogs(from: ended.id) }
                    household.endedHousehold = nil
                }
            } message: {
                Text("\(DogNames.label(household.endedHousehold?.names ?? [])) came from the household. Remove them from this iPhone, or keep them and their history? Your own dogs stay either way.")
            }
            // A walk running on the Apple Watch gets the same live screen here, on any tab.
            .fullScreenCover(isPresented: Binding(get: { watchCoverUp }, set: { up in
                watchCoverUp = up
                if !up && watchWalk.latest != nil { watchWalk.hidden = true }
            })) {
                WatchWalkView()
            }
            .onChange(of: showsWatchWalk, initial: true) { _, show in syncWatchCover(show) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { syncWatchCover(showsWatchWalk) }
            }
        }
    }
}

/// Puts the keyboard away, wherever it was opened. Used when a page closes or the tab changes,
/// so the keyboard never stays up over a page that has nothing to type into.
enum Keyboard {
    @MainActor
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

enum TabSwipe {
    /// Settings switch, in Accessibility: "Swipe between tabs".
    static let enabledKey = "a11y.tabSwipe"

    /// When a finger last moved clearly sideways across a page.
    static var lastSideways = Date.distantPast

    /// True right after a sideways swipe. A swipe that starts and ends on a big card would otherwise
    /// also count as a tap on it (that's how Waffles' history opened when swiping from Dogs to Today).
    static var recentlySwiped: Bool { Date().timeIntervalSince(lastSideways) < 0.7 }
}

/// A NavigationLink that ignores the "tap" at the end of a sideways swipe between tabs.
struct SwipeSafeLink<Destination: View, Label: View>: View {
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let label: () -> Label
    @State private var open = false

    var body: some View {
        Button {
            guard !TabSwipe.recentlySwiped else { return }
            open = true
        } label: {
            label()
        }
        .navigationDestination(isPresented: $open) { destination() }
    }
}

/// Places that use sideways swipes themselves (like swipe to delete), so tab swiping leaves them alone.
/// Each place belongs to one tab, so a place on another tab (still remembered while that tab
/// sits in the background) never blocks a swipe on this one.
enum NoTabSwipeZones {
    static var frames: [UUID: (tab: Int, rect: CGRect)] = [:]
    static func contains(_ point: CGPoint, tab: Int) -> Bool {
        frames.values.contains { ($0.tab == tab || $0.tab < 0) && $0.rect.contains(point) }
    }
}

private struct TabPageIndexKey: EnvironmentKey {
    static let defaultValue = -1
}

extension EnvironmentValues {
    /// Which tab a view is on, for NoTabSwipeZones.
    var tabPageIndex: Int {
        get { self[TabPageIndexKey.self] }
        set { self[TabPageIndexKey.self] = newValue }
    }
}

extension View {
    /// Marks this view as a place where a sideways swipe belongs to the view, not the tabs.
    func noTabSwipe() -> some View { modifier(NoTabSwipeZone()) }
}

private struct NoTabSwipeZone: ViewModifier {
    @State private var id = UUID()
    @Environment(\.tabPageIndex) private var tab
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { NoTabSwipeZones.frames[id] = (tab, $0) }
            .onDisappear { NoTabSwipeZones.frames[id] = nil }
    }
}

/// Swipe left or right anywhere to go to the next tab. It switches straight away, no slide.
struct TabPage: ViewModifier {
    let index: Int
    @Binding var selection: Int
    let count: Int

    @AppStorage(TabSwipe.enabledKey) private var swipeEnabled = true
    @AppStorage(TabBarPrefs.styleKey) private var barStyle = "apple"

    func body(content: Content) -> some View {
        let custom = barStyle == "loki"
        content
            // LOKI's own bar replaces Apple's, and the page leaves room for it.
            .toolbar(custom ? .hidden : .automatic, for: .tabBar)
            .safeAreaPadding(.bottom, custom ? 64 : 0)
            .environment(\.tabPageIndex, index)
            .simultaneousGesture(
                DragGesture(minimumDistance: 40, coordinateSpace: .global)
                    .onChanged { value in
                        // Scrolling down tucks LOKI's bar away, scrolling up brings it back.
                        let dx = value.translation.width, dy = value.translation.height
                        if abs(dx) > 25, abs(dx) > abs(dy) { TabSwipe.lastSideways = .now }
                        guard custom, abs(dy) > 30, abs(dy) > abs(dx) * 1.5 else { return }
                        TabBarState.shared.scrolled(down: dy < 0)
                    }
                    .onEnded { value in
                        let dx = value.translation.width, dy = value.translation.height
                        // Only clearly sideways swipes, not from the very left edge (that's "back"),
                        // and not on rows that swipe themselves.
                        guard swipeEnabled, abs(dx) > 70, abs(dx) > abs(dy) * 2, value.startLocation.x > 20,
                              !NoTabSwipeZones.contains(value.startLocation, tab: index) else { return }
                        let next = selection + (dx < 0 ? 1 : -1)
                        guard (0..<count).contains(next) else { return }
                        // The finger lifts on the new page: that lift is not a tap on what's under it.
                        TabSwipe.lastSideways = .now
                        var instant = Transaction()
                        instant.disablesAnimations = true
                        Keyboard.dismiss()
                        withTransaction(instant) { selection = next }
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
