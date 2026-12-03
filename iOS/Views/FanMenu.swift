import SwiftUI
import SwiftData

struct FanItem: Identifiable {
    let id: String
    let symbol: String
    let label: String
    let action: () -> Void
}

/// True while a FanMenu is open, so the page title can step back out of the way.
struct FanOpenKey: PreferenceKey {
    static var defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// The same top-right control on every main page: your dog's photo. Tap it and the other buttons
/// fling out to the left like a stretched rubber band, overshoot, snap back and wobble for a moment.
/// Tap the photo again for its own action (usually the profile). They tuck away again after a few seconds.
/// With VoiceOver on, every button is simply shown.
struct FanMenu<Trigger: View>: View {
    /// Leftmost first. The one next to the photo is last.
    let items: [FanItem]
    let triggerLabel: String
    /// What the photo does once the buttons are out. Nil means it just tucks them away.
    var openAction: (() -> Void)? = nil
    @ViewBuilder let trigger: () -> Trigger

    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    /// Loose and springy: about a 50% overshoot that settles in roughly two seconds.
    private var rubberBand: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .interpolatingSpring(mass: 1, stiffness: 95, damping: 4.2)
    }

    private var showing: Bool { open || voiceOver }

    var body: some View {
        Button {
            if voiceOver {
                openAction?()
            } else if open {
                close()
                openAction?()
            } else {
                withAnimation(rubberBand) { open = true }
            }
        } label: {
            trigger()
                .rotationEffect(.degrees(open ? -10 : 0))
                .scaleEffect(open ? 1.08 : 1)
                .animation(rubberBand, value: open)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voiceOver || open ? triggerLabel : "\(triggerLabel). More buttons")
        .accessibilityHint(voiceOver || open ? "" : "Shows \(items.map(\.label).joined(separator: ", "))")
        // The buttons fly out over the title, to the left of the photo, without moving anything else.
        .overlay(alignment: .trailing) {
            HStack(spacing: 10) {
                if showing {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        // The farthest button travels the farthest, so the row stretches out.
                        let distance = CGFloat(items.count - index) * 50
                        Button {
                            close()
                            item.action()
                        } label: {
                            Image(systemName: item.symbol)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                                .frame(width: 42, height: 42)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .glassOrb()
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
                // Room for the photo itself.
                Color.clear.frame(width: 44, height: 1)
            }
            .fixedSize()
        }
        .preference(key: FanOpenKey.self, value: open)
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

/// The top of Today, Dogs and Share: the title on the left and the photo button on the right, on one line,
/// so there's no empty bar above the page. The title fades back while the buttons are out.
struct PageTopBar<Title: View, Trailing: View>: View {
    var subtitle: String? = nil
    @ViewBuilder let title: () -> Title
    @ViewBuilder let trailing: () -> Trailing
    @State private var fanOpen = false

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                if let subtitle {
                    Text(subtitle).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
                title()
            }
            .opacity(fanOpen ? 0.12 : 1)
            .blur(radius: fanOpen ? 3 : 0)
            .animation(.easeOut(duration: 0.2), value: fanOpen)
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.top, 4)
        .onPreferenceChange(FanOpenKey.self) { fanOpen = $0 }
    }
}

/// The big page title used in PageTopBar.
struct PageTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.largeTitle.weight(.heavy)).lineLimit(1).accessibilityAddTraits(.isHeader)
    }
}

/// The order dogs appear in, chosen on the Dogs page. Kept on this iPhone.
enum DogOrder {
    static let key = "dogs.order"

    static func sorted(_ dogs: [Dog], raw: String) -> [Dog] {
        let ids = raw.split(separator: ",").map(String.init)
        return dogs.sorted { a, b in
            let ia = ids.firstIndex(of: a.id.uuidString) ?? Int.max
            let ib = ids.firstIndex(of: b.id.uuidString) ?? Int.max
            return ia == ib ? a.createdAt < b.createdAt : ia < ib
        }
    }
}

/// Drag dogs into the order you like.
struct ReorderDogsView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @AppStorage(DogOrder.key) private var orderRaw = ""
    @Environment(\.dismiss) private var dismiss
    @State private var order: [Dog] = []

    var body: some View {
        List {
            ForEach(order) { dog in
                HStack(spacing: 12) {
                    DogAvatar(dog: dog, size: 36)
                    Text(dog.name).font(.headline)
                }
            }
            .onMove { from, to in order.move(fromOffsets: from, toOffset: to) }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiGold, .lokiPeach, .lokiMint]))
        .navigationTitle("Arrange dogs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    orderRaw = order.map(\.id.uuidString).joined(separator: ",")
                    dismiss()
                }
                .fontWeight(.bold)
            }
        }
        .onAppear { order = DogOrder.sorted(dogs, raw: orderRaw) }
    }
}

/// Swipe a row left to show a red Delete button (swipe all the way to delete at once),
/// or touch and hold it for a Delete menu. VoiceOver gets a Delete action.
struct SwipeDeleteRow<Content: View>: View {
    let onDelete: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var offset: CGFloat = 0
    @State private var open = false
    private let reveal: CGFloat = 84

    var body: some View {
        ZStack(alignment: .trailing) {
            Button(role: .destructive) { delete() } label: {
                Image(systemName: "trash.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: reveal - 8)
                    .frame(maxHeight: .infinity)
                    .background(Color.lokiCoral, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .opacity(offset < -6 ? 1 : 0)
            .accessibilityHidden(true)

            content()
                .contextMenu {
                    Button(role: .destructive) { delete() } label: { Label("Delete", systemImage: "trash") }
                }
                .offset(x: offset)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 18)
                        .onChanged { value in
                            // Only sideways drags; up and down still scroll the page.
                            guard abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                            offset = min(0, max(-reveal * 2.2, value.translation.width + (open ? -reveal : 0)))
                        }
                        .onEnded { _ in
                            if offset < -reveal * 1.8 {
                                delete()
                                return
                            }
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                open = offset < -reveal / 2
                                offset = open ? -reveal : 0
                            }
                        }
                )
        }
        .noTabSwipe()
        .accessibilityAction(named: "Delete") { delete() }
        .sensoryFeedback(.impact(weight: .light), trigger: open)
    }

    private func delete() {
        withAnimation(.easeOut(duration: 0.2)) { offset = 0; open = false }
        withAnimation { onDelete() }
    }
}
