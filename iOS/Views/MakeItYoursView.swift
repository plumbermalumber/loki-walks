import SwiftUI

/// Your own names for the four activities, used on the iPhone, the watch and Siri's replies.
/// "Walk" can be "Sniffari", "Play" can be "Zoomies". Leave a box empty for the standard name.
struct MakeItYoursView: View {
    @State private var names: [String: String] = CustomNames.all
    private let kinds: [ActivityKind] = [.walk, .play, .jog, .bathroom]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Activity names", systemImage: "character.cursor.ibeam")
                        .font(.headline)
                    ForEach(kinds) { kind in
                        HStack(spacing: 12) {
                            Image(systemName: kind.symbol)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(kind.color)
                                .frame(width: 28)
                            TextField(kind.standardTitle, text: binding(kind))
                                .textInputAutocapitalization(.words)
                                .submitLabel(.done)
                                .padding(.horizontal, 12).padding(.vertical, 10)
                                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    Text("Up to \(CustomNames.maxLength) letters, so it fits on your watch. Leave a box empty to keep the standard name.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(16)
                .glassCard(radius: 24)

                VStack(alignment: .leading, spacing: 8) {
                    Label("Your dogs' names", systemImage: "pawprint.fill")
                        .font(.headline)
                    Text("Your dogs' names go on every walk: \"\(example(1))\", \"\(example(2))\", \"\(example(3))\".")
                        .font(.subheadline)
                    Text("With 4 or more dogs on one walk, the screen shows the first two and a count, like \"\(example(4))\", so it still fits on your watch. Siri and the spoken lines always say every name.")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("With more than one dog, every walk starts with all of them checked. After that, LOKI remembers who came last time. Uncheck anyone who stayed home, even mid-walk on the watch: tap the names at the top.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(radius: 24)
            }
            .padding(16)
        }
        .background(GlowBackground(colors: [.lokiLilac, .lokiMint, .lokiSky]))
        .navigationTitle("Make it yours")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .onDisappear {
            Keyboard.dismiss()
            CustomNames.all = names
            // The watch gets the new names right away.
            PhoneSync.shared.pushSnapshot()
        }
    }

    private func binding(_ kind: ActivityKind) -> Binding<String> {
        Binding(
            get: { names[kind.rawValue] ?? "" },
            set: { names[kind.rawValue] = String($0.prefix(CustomNames.maxLength)) })
    }

    private func example(_ count: Int) -> String {
        let walk = names[ActivityKind.walk.rawValue].flatMap { $0.isEmpty ? nil : $0 } ?? ActivityKind.walk.standardTitle
        let sample = ["Loki", "Benny", "Charles", "Pip"]
        return "\(walk) · \(DogNames.label(Array(sample.prefix(count))))"
    }
}
