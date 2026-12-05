import SwiftUI

/// Settings, Apple Watch, Watch screens: drag to change the order of the screens on the watch.
/// The first one is what the watch opens on.
struct WatchOrderView: View {
    @State private var order = WatchScreen.order()

    var body: some View {
        List {
            Section {
                ForEach(order) { screen in
                    Label(screen.title, systemImage: screen.symbol)
                        .font(.body.weight(.semibold))
                }
                .onMove { from, to in
                    order.move(fromOffsets: from, toOffset: to)
                    save()
                }
            } footer: {
                Text("Drag the handles to reorder. Your watch opens on the top one and you turn the Digital Crown for the rest.")
            }
            Section {
                Button("Back to the usual order") {
                    order = WatchScreen.standard
                    save()
                }
                .disabled(order == WatchScreen.standard)
            }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiLilac]))
        .navigationTitle("Watch screens")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func save() {
        WatchScreen.save(order)
        PhoneSync.shared.pushSnapshot()
    }
}
