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

enum AppTab: Int, CaseIterable, Identifiable {
    case today, rewards, dogs, vet

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .today: return "Today"
        case .rewards: return "Rewards"
        case .dogs: return "Dogs"
        case .vet: return "Vet"
        }
    }

    var symbol: String {
        switch self {
        case .today: return "sun.max.fill"
        case .rewards: return "medal.fill"
        case .dogs: return "pawprint.fill"
        case .vet: return "square.and.arrow.up"
        }
    }
}

struct RootView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @State private var tab: AppTab = .today
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if dogs.isEmpty {
            WelcomeView()
        } else {
            ZStack(alignment: .bottom) {
                // All four screens stay alive (so they keep their place), and "unfold" in and out.
                ZStack {
                    ForEach(AppTab.allCases) { page in
                        screen(page)
                            .modifier(UnfoldModifier(position: position(of: page), reduceMotion: reduceMotion))
                            .allowsHitTesting(page == tab)
                            .accessibilityHidden(page != tab)
                            .zIndex(page == tab ? 1 : 0)
                    }
                }
                .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 64) }

                LokiTabBar(selection: $tab)
            }
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.6, dampingFraction: 0.85), value: tab)
        }
    }

    /// -1 for screens to the left of the current one, 1 for the right, 0 for the current one.
    private func position(of page: AppTab) -> Double {
        page == tab ? 0 : (page.rawValue < tab.rawValue ? -1 : 1)
    }

    @ViewBuilder
    private func screen(_ page: AppTab) -> some View {
        switch page {
        case .today: TodayView()
        case .rewards: RewardsView()
        case .dogs: DogsView()
        case .vet: VetView()
        }
    }
}

/// A screen opens like a page swinging out from its edge (a nod to a foldable opening),
/// and the old one folds away toward the other side. A simple fade with Reduce Motion on.
struct UnfoldModifier: ViewModifier {
    let position: Double
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        let hidden = position != 0
        content
            .opacity(hidden ? 0 : 1)
            .scaleEffect(reduceMotion || !hidden ? 1 : 0.94)
            .rotation3DEffect(.degrees(reduceMotion ? 0 : position * -60),
                              axis: (x: 0, y: 1, z: 0),
                              anchor: position < 0 ? .leading : .trailing,
                              perspective: 0.5)
    }
}

/// A floating glass tab bar. The highlight glides between tabs.
struct LokiTabBar: View {
    @Binding var selection: AppTab
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                let selected = tab == selection
                Button { selection = tab } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbol)
                            .symbolEffect(.bounce, value: selected)
                        if selected {
                            Text(tab.title).lineLimit(1).fixedSize()
                        }
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(selected ? Color.lokiMint : Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background {
                        if selected {
                            Capsule()
                                .fill(Color.lokiMint.opacity(0.18))
                                .overlay(Capsule().strokeBorder(Color.lokiMint.opacity(0.4)))
                                .matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
        .shadow(color: .black.opacity(0.4), radius: 20, y: 8)
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Picks the selected dog, falling back to the first one.
func currentDog(_ dogs: [Dog], selectedID: String) -> Dog? {
    dogs.first { $0.id.uuidString == selectedID } ?? dogs.first
}
