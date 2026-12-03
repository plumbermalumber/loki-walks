import SwiftUI

/// Settings for the buttons at the top of Today.
enum TodayToolbar {
    /// Only the dog's photo shows; tap it to fan out the rest.
    static let compactKey = "today.compactButtons"
    /// The phone button joins that group instead of sitting on the left.
    static let groupContactsKey = "today.groupContacts"
}

/// "Start a walk", then "Start a jog", then "Start a play session", rolling over every couple of seconds,
/// so it's clear the button leads to all three.
struct RotatingStartLabel: View {
    /// The activity showing right now, so tapping "Start a jog" opens with Jog picked.
    @Binding var current: ActivityKind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    private let kinds: [ActivityKind] = [.walk, .jog, .play]

    private func words(_ kind: ActivityKind) -> String {
        switch kind {
        case .walk: return "Start a walk"
        case .jog: return "Start a jog"
        default: return "Start a play session"
        }
    }

    var body: some View {
        Group {
            if reduceMotion {
                Label("Start a walk, jog or play", systemImage: "play.fill")
                    .onAppear { current = .walk }
            } else {
                let kind = kinds[index]
                HStack(spacing: 8) {
                    Image(systemName: kind.symbol)
                        .contentTransition(.symbolEffect(.replace))
                    Text(words(kind))
                        .id(index)
                        .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                                removal: .move(edge: .top).combined(with: .opacity)))
                }
                .clipped()
                .task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(2.2))
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { index = (index + 1) % kinds.count }
                        current = kinds[index]
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Start a walk, jog or play")
    }
}

/// Who to call: the vet, an emergency vet, and a backup person. One tap to call or text.
struct ContactsView: View {
    let dog: Dog
    @Environment(\.dismiss) private var dismiss

    private struct Entry: Identifiable {
        let role: String
        let name: String
        let phone: String
        let symbol: String
        var id: String { role }
    }

    private var entries: [Entry] {
        [Entry(role: "Vet", name: dog.vetName, phone: dog.vetPhone, symbol: "stethoscope"),
         Entry(role: "Emergency vet", name: dog.emergencyVetName, phone: dog.emergencyVetPhone, symbol: "cross.case.fill"),
         Entry(role: "Backup person", name: dog.backupName, phone: dog.backupPhone, symbol: "person.fill")]
            .filter { !$0.phone.trimmingCharacters(in: .whitespaces).isEmpty || !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    var body: some View {
        List {
            if entries.isEmpty {
                Section {
                    Text("No contacts yet. Add a vet, an emergency vet and a backup person in \(dog.name)'s profile.")
                        .foregroundStyle(.secondary)
                    NavigationLink("Open \(dog.name)'s profile") { DogEditView(dog: dog) }
                }
            }
            ForEach(entries) { entry in
                Section(entry.role) {
                    HStack(spacing: 12) {
                        Image(systemName: entry.symbol)
                            .foregroundStyle(Color.lokiMint)
                            .frame(width: 36, height: 36)
                            .background(Color.lokiMint.opacity(0.15), in: Circle())
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name.isEmpty ? entry.role : entry.name).font(.headline)
                            if !entry.phone.isEmpty {
                                Text(entry.phone).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if let call = url("tel", entry.phone) {
                            Link(destination: call) { Image(systemName: "phone.fill") }
                                .buttonStyle(.borderedProminent)
                                .accessibilityLabel("Call \(entry.name.isEmpty ? entry.role : entry.name)")
                        }
                        if let text = url("sms", entry.phone) {
                            Link(destination: text) { Image(systemName: "message.fill") }
                                .buttonStyle(.bordered)
                                .accessibilityLabel("Text \(entry.name.isEmpty ? entry.role : entry.name)")
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiCoral]))
        .navigationTitle("Contacts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) }
        }
    }

    private func url(_ scheme: String, _ phone: String) -> URL? {
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        guard !digits.isEmpty else { return nil }
        return URL(string: "\(scheme):\(digits)")
    }
}
