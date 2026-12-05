import SwiftUI
import SwiftData

/// "Start a walk", then "Start a jog", then "Start a play session", rolling over every couple of seconds,
/// so it's clear the button leads to all three.
struct RotatingStartLabel: View {
    /// The activity showing right now, so tapping "Start a jog" opens with Jog picked.
    @Binding var current: ActivityKind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    private let kinds: [ActivityKind] = [.walk, .jog, .play]

    private func words(_ kind: ActivityKind) -> String {
        // Their own name for it, if they set one: "Start Sniffari".
        if let custom = CustomNames.name(for: kind) { return "Start \(custom)" }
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

/// Today's card for what's coming up at the vet: shots due soon (or overdue) and the next visit.
/// Off to start with; add it in Customize Today. Reminders for these are in Settings, Notifications.
struct CareCard: View {
    let dog: Dog
    @Query(sort: \Vaccine.given, order: .reverse) private var vaccines: [Vaccine]
    @State private var addingShot = false

    private struct Item: Identifiable {
        let id: String
        let title: String
        let date: Date
        let symbol: String
        let tint: Color
    }

    /// The latest record of each shot that has a due date, then the next vet visit, soonest first.
    private var items: [Item] {
        var seen = Set<String>()
        var list: [Item] = []
        for shot in vaccines where shot.dogID == dog.id {
            let key = shot.name.lowercased()
            guard !seen.contains(key), let due = shot.due else { continue }
            seen.insert(key)
            list.append(Item(id: shot.id.uuidString, title: shot.name, date: due, symbol: "syringe.fill",
                             tint: due < .now ? .lokiCoral : .lokiMint))
        }
        if let visit = dog.nextVetVisit, visit > .now {
            list.append(Item(id: "vet", title: dog.vetName.isEmpty ? "Vet visit" : dog.vetName, date: visit,
                             symbol: "stethoscope", tint: .lokiSky))
        }
        return Array(list.sorted { $0.date < $1.date }.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "cross.case.fill").accessibilityHidden(true)
                Text("Shots and vet visits").font(.subheadline.weight(.bold))
                Spacer(minLength: 0)
                Button { addingShot = true } label: {
                    Image(systemName: "plus").font(.subheadline.weight(.bold))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
                .glassOrb()
                .accessibilityLabel("Add a shot")
            }
            .foregroundStyle(Color.lokiMint)

            if items.isEmpty {
                Text("Nothing coming up. Add a shot with +, or a vet visit on \(dog.name)'s Dogs page.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(items) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(item.tint)
                            .frame(width: 24)
                        Text(item.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(when(item.date))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(item.date < .now ? Color.lokiCoral : .secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(16)
        .glassCard(radius: 24)
        .sheet(isPresented: $addingShot) { NavigationStack { VaccineEditView(dog: dog) } }
    }

    private func when(_ date: Date) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: date)).day ?? 0
        switch days {
        case ..<0: return "Overdue, \(date.formatted(.dateTime.month(.abbreviated).day()))"
        case 0: return "Today"
        case 1: return "Tomorrow"
        case 2...13: return "In \(days) days"
        default: return date.formatted(.dateTime.month(.abbreviated).day())
        }
    }
}
