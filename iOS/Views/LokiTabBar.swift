import SwiftUI
import Observation

/// Choices for the tab bar, in Settings, Appearance.
enum TabBarPrefs {
    /// "apple" (Apple's tab bar, tucks to the left) or "loki" (the same idea, tucking to the right).
    static let styleKey = "tabbar.style"
}

/// Whether the right-side bar is tucked into one button. Scrolling down tucks it, scrolling up brings it back.
@Observable
final class TabBarState {
    static let shared = TabBarState()
    var collapsed = false

    func scrolled(down: Bool) {
        guard collapsed != down else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { collapsed = down }
    }
}

/// Follows a page's scrolling for LOKI's own bar. Reads the real scroll position (iOS 18 and later),
/// which is steadier than watching finger drags, so it works on every page, including Today.
struct TucksTabBar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { old, new in
                if new < 24 {
                    TabBarState.shared.scrolled(down: false)
                } else if abs(new - old) > 4 {
                    TabBarState.shared.scrolled(down: new > old)
                }
            }
        } else {
            content
        }
    }
}

extension View {
    func tucksTabBar() -> some View { modifier(TucksTabBar()) }
}

struct TabItemInfo: Identifiable {
    let tag: Int
    let title: String
    let symbol: String
    var id: Int { tag }
}

/// A mirror of Apple's tab bar for people who want it on the right: one glass bar that,
/// while you scroll down, shrinks into a small button of the current tab at the right edge.
/// Same glass, same spring. Tap the button (or scroll up) to bring the bar back.
struct LokiTabBar: View {
    @Binding var selection: Int
    let items: [TabItemInfo]
    @State private var state = TabBarState.shared
    @Namespace private var glass
    @AppStorage(AppTheme.key) private var themeRaw = AppTheme.loki.rawValue
    private var accent: Color { (AppTheme(rawValue: themeRaw) ?? .loki).accent }

    var body: some View {
        GlassGroup {
            HStack(spacing: 2) {
                ForEach(items) { item in
                    if !state.collapsed || item.tag == selection {
                        tab(item)
                            .transition(.opacity.combined(with: .scale(scale: 0.6, anchor: .trailing)))
                    }
                }
            }
            .padding(state.collapsed ? 4 : 5)
            .modifier(BarGlass(shape: Capsule(), id: "bar", space: glass))
        }
        .frame(maxWidth: .infinity, alignment: state.collapsed ? .trailing : .center)
        .padding(.horizontal, 18)
        .padding(.bottom, 4)
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: state.collapsed)
    }

    private func tab(_ item: TabItemInfo) -> some View {
        let small = state.collapsed
        return Button {
            if small {
                state.scrolled(down: false)
            } else {
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { selection = item.tag }
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: item.symbol).font(.system(size: small ? 20 : 19, weight: .semibold))
                if !small {
                    Text(item.title).font(.caption2.weight(.semibold))
                }
            }
            .foregroundStyle(item.tag == selection ? accent : Color.primary)
            .frame(width: small ? 48 : 72, height: small ? 48 : 54)
            .background {
                if item.tag == selection && !small {
                    Capsule().fill(Color.white.opacity(0.12))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(small ? "\(item.title). Show all tabs" : item.title)
        .accessibilityAddTraits(item.tag == selection ? [.isSelected] : [])
    }
}

/// Real Liquid Glass on iOS 26 (pieces with the same family melt together as they move), frosted glass before that.
private struct BarGlass<S: Shape>: ViewModifier {
    let shape: S
    let id: String
    let space: Namespace.ID

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular.interactive(), in: shape)
                .glassEffectID(id, in: space)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(Color.white.opacity(0.15), lineWidth: 1))
                .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
        }
    }
}

private struct GlassGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 24) { content }
        } else {
            content
        }
    }
}

/// The Tab bar card in Settings, Appearance.
struct TabBarSettingsCard: View {
    @AppStorage(TabBarPrefs.styleKey) private var style = "apple"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tab bar tucks to the").font(.headline)
            GlassSegmented(options: ["apple", "loki"], selection: $style.animation(),
                           title: { $0 == "apple" ? "Left" : "Right" })
            Text("While you scroll down, the tab bar shrinks to one button on this side. Scroll up or tap it to bring it back.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .glassCard()
    }
}
