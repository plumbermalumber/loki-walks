import SwiftUI

/// Where the "tuck the top buttons away" choice is stored. Used on Today, Dogs and a dog's page.
enum TuckedButtons {
    static let key = "today.compactButtons"
    /// The top-left button joins the group too. On by default.
    static let leftKey = "today.groupContacts"
}

struct FanItem: Identifiable {
    let id: String
    let symbol: String
    let label: String
    let action: () -> Void
}

/// One button that, when tapped, flings the others out to the left like a stretched rubber band:
/// they overshoot, snap back and wobble for a moment before settling. Tap the trigger again
/// for its own action. They tuck themselves away again after a few seconds.
struct FanMenu<Trigger: View>: View {
    let items: [FanItem]
    let triggerLabel: String
    /// What the trigger does once the buttons are out. Nil means it just tucks them away.
    var openAction: (() -> Void)? = nil
    @ViewBuilder let trigger: () -> Trigger

    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Loose and springy: about a 50% overshoot that settles in roughly two seconds.
    private var rubberBand: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .interpolatingSpring(mass: 1, stiffness: 95, damping: 4.2)
    }

    var body: some View {
        HStack(spacing: 18) {
            if open {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    // The farthest button travels the farthest, so the row stretches out.
                    let distance = CGFloat(items.count - index) * 46
                    Button {
                        close()
                        item.action()
                    } label: {
                        Image(systemName: item.symbol)
                    }
                    .accessibilityLabel(item.label)
                    .transition(.asymmetric(
                        insertion: .offset(x: distance)
                            .combined(with: .scale(scale: 0.4))
                            .combined(with: .opacity)
                            .animation(rubberBand.delay(Double(items.count - 1 - index) * 0.05)),
                        removal: .offset(x: distance * 0.6)
                            .combined(with: .scale(scale: 0.5))
                            .combined(with: .opacity)
                            .animation(.easeIn(duration: 0.18))))
                }
            }
            Button {
                if open {
                    if let openAction { close(); openAction() } else { close() }
                } else {
                    withAnimation(rubberBand) { open = true }
                }
            } label: {
                trigger()
                    .rotationEffect(.degrees(open ? -10 : 0))
                    .scaleEffect(open ? 1.08 : 1)
                    .animation(rubberBand, value: open)
            }
            .accessibilityLabel(open ? triggerLabel : "\(triggerLabel). More buttons")
            .accessibilityHint(open ? "" : "Shows \(items.map(\.label).joined(separator: ", "))")
        }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: open)
        .task(id: open) {
            guard open else { return }
            try? await Task.sleep(for: .seconds(6))
            close()
        }
    }

    private func close() {
        withAnimation(.easeIn(duration: 0.18)) { open = false }
    }
}
