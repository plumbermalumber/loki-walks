import SwiftUI
import Observation

/// Choices for the tab bar, in Settings, Appearance.
enum TabBarPrefs {
    /// "apple" (the system tab bar) or "loki" (LOKI's own floating glass bar).
    static let styleKey = "tabbar.style"
    /// "left" or "right": where the LOKI bar tucks itself while you scroll.
    static let sideKey = "tabbar.side"
    /// "sideways" or "upward": how the tucked bar opens when you tap it.
    static let unfoldKey = "tabbar.unfold"
}

/// Whether the LOKI bar is tucked into one round button. Scrolling down tucks it, scrolling up brings it back.
@Observable
final class TabBarState {
    static let shared = TabBarState()
    var collapsed = false
    var fanned = false

    func scrolled(down: Bool) {
        guard collapsed != down || fanned else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
            collapsed = down
            fanned = false
        }
    }
}

struct TabItemInfo: Identifiable {
    let tag: Int
    let title: String
    let symbol: String
    var id: Int { tag }
}

/// LOKI's own tab bar: a floating glass bar that tucks into one glass button on the left or right
/// while you scroll. Tap the button to open it sideways again, or upward as a column of buttons.
/// On iOS 26 the pieces are real Liquid Glass and melt into each other as they move.
struct LokiTabBar: View {
    @Binding var selection: Int
    let items: [TabItemInfo]
    @State private var state = TabBarState.shared
    @AppStorage(TabBarPrefs.sideKey) private var side = "left"
    @AppStorage(TabBarPrefs.unfoldKey) private var unfold = "sideways"
    @Namespace private var glass

    private var onRight: Bool { side == "right" }
    private var current: TabItemInfo { items.first { $0.tag == selection } ?? items[0] }

    var body: some View {
        GlassGroup {
            if state.collapsed {
                tucked
            } else {
                fullBar
            }
        }
        .frame(maxWidth: .infinity, alignment: state.collapsed ? (onRight ? .trailing : .leading) : .center)
        .padding(.horizontal, 18)
        .padding(.bottom, 4)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: state.collapsed)
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: state.fanned)
        .sensoryFeedback(.impact(weight: .light), trigger: state.fanned)
    }

    // MARK: The full bar

    private var fullBar: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                Button { pick(item.tag) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.symbol).font(.system(size: 19, weight: .semibold))
                        Text(item.title).font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(item.tag == selection ? Color.lokiMint : Color.primary)
                    .frame(width: 72, height: 54)
                    .background {
                        if item.tag == selection {
                            Capsule().fill(Color.white.opacity(0.12))
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(item.tag == selection ? [.isSelected] : [])
            }
        }
        .padding(5)
        .modifier(BarGlass(shape: Capsule(), id: "bar", space: glass))
    }

    // MARK: Tucked

    private var tucked: some View {
        VStack(alignment: onRight ? .trailing : .leading, spacing: 12) {
            if state.fanned {
                // The other tabs, stacked upward above the button.
                ForEach(Array(items.filter { $0.tag != selection }.reversed())) { item in
                    Button { pick(item.tag) } label: {
                        HStack(spacing: 10) {
                            if onRight { label(item.title) }
                            orb(item.symbol, tint: .primary)
                                .modifier(BarGlass(shape: Circle(), id: "tab\(item.tag)", space: glass))
                            if !onRight { label(item.title) }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                }
            }
            Button {
                if unfold == "upward" {
                    state.fanned.toggle()
                } else {
                    state.collapsed = false
                }
            } label: {
                orb(state.fanned ? "xmark" : current.symbol, tint: .lokiMint)
                    .modifier(BarGlass(shape: Circle(), id: "bar", space: glass))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.fanned ? "Close tabs" : "\(current.title). Show all tabs")
        }
    }

    private func orb(_ symbol: String, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 21, weight: .semibold))
            .foregroundStyle(tint)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 58, height: 58)
            .contentShape(Circle())
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.bold))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .transition(.opacity.combined(with: .scale(scale: 0.8)))
    }

    private func pick(_ tag: Int) {
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { selection = tag }
        if state.fanned { state.fanned = false }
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
    @AppStorage(TabBarPrefs.sideKey) private var side = "left"
    @AppStorage(TabBarPrefs.unfoldKey) private var unfold = "sideways"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tab bar").font(.headline)
            GlassSegmented(options: ["apple", "loki"], selection: $style.animation(),
                           title: { $0 == "apple" ? "Apple" : "LOKI glass" })
            if style == "loki" {
                Text("Tucks away to").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                GlassSegmented(options: ["left", "right"], selection: $side,
                               title: { $0 == "left" ? "Left" : "Right" })
                Text("Tap it to open").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                GlassSegmented(options: ["sideways", "upward"], selection: $unfold,
                               title: { $0 == "sideways" ? "Sideways" : "Upward" })
            }
            Text(style == "apple"
                 ? "Apple's tab bar. It shrinks to the left while you scroll."
                 : "LOKI's floating glass bar. Scroll down and it tucks into one button. Tap the button to open it again. Upward stacks the tabs in a column above your thumb.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .glassCard()
    }
}
