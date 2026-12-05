import SwiftUI
import SwiftData

/// One care item in a row: its icon, name, when it's due, and a round check to mark it done.
/// After it's done the check stays filled (with the time), so it's clear it was given.
/// Tap the check again to take it back.
struct CareRow: View {
    let item: CareItem
    let logs: [CareLog]
    var onOpen: (() -> Void)?

    @State private var justDone = false

    private var done: Bool { CareSchedule.isDone(item, in: logs) }

    var body: some View {
        let status = CareSchedule.status(item, in: logs)
        HStack(spacing: 12) {
            Button {
                guard !TabSwipe.recentlySwiped else { return }
                onOpen?()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: item.kind.symbol)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(item.kind.tint)
                        .frame(width: 34, height: 34)
                        .background(item.kind.tint.opacity(0.16), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(subtitle(status.text))
                            .font(.caption.weight(status.urgent ? .bold : .regular))
                            .foregroundStyle(status.urgent ? Color.lokiCoral : .secondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(onOpen == nil)

            Button {
                guard !TabSwipe.recentlySwiped, !item.paused else { return }
                if done {
                    DataController.shared.undoCare(item)
                } else {
                    DataController.shared.logCare(item)
                    justDone.toggle()
                }
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(done ? item.kind.tint : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(item.paused)
            .accessibilityLabel(done ? "\(item.kind.doneWord). Tap to undo" : "Mark \(item.title) done")
        }
        .sensoryFeedback(.success, trigger: justDone)
    }

    private func subtitle(_ status: String) -> String {
        let dose = item.dose.trimmingCharacters(in: .whitespaces)
        let every = CareFormat.every(item.everyHours)
        return [status, dose.isEmpty ? nil : dose, every].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Care on the dog's page: everything kept up with, and buttons to add more.
struct CareList: View {
    let dog: Dog
    @Query(sort: \CareItem.createdAt) private var allItems: [CareItem]
    @Query(sort: \CareLog.date, order: .reverse) private var logs: [CareLog]
    @State private var editing: CareItem?
    @State private var adding: CareKind?

    private var items: [CareItem] { allItems.filter { $0.dogID == dog.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(items) { item in
                CareRow(item: item, logs: logs) { editing = item }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            // Add buttons for what isn't set up yet (medicines can be added any number of times).
            let missing = CareKind.allCases.filter { kind in kind == .medication || !items.contains { $0.kind == kind } }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(missing) { kind in
                    Button { adding = kind } label: {
                        Label(kind == .medication ? "Add medicine" : kind.title, systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .foregroundStyle(kind.tint)
                            .background(kind.tint.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .sheet(item: $editing) { item in NavigationStack { CareEditView(dog: dog, item: item, kind: item.kind) } }
        .sheet(item: $adding) { kind in NavigationStack { CareEditView(dog: dog, item: nil, kind: kind) } }
    }
}

/// Set up or change one care item: the schedule (starting from vet guidance), the reminder,
/// and for medicine the name and dose. Shows the history, so you know when it was last done.
struct CareEditView: View {
    let dog: Dog
    let item: CareItem?
    let kind: CareKind

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \CareLog.date, order: .reverse) private var allLogs: [CareLog]

    @State private var name = ""
    @State private var dose = ""
    @State private var everyHours = 24
    @State private var reminds = true
    @State private var remindTime = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: .now) ?? .now
    @State private var doneBefore = false
    @State private var lastDone = Date()
    @State private var paused = false
    @State private var confirmDelete = false
    @State private var loggingNote = ""
    @State private var loaded = false

    private var logs: [CareLog] { item.map { item in allLogs.filter { $0.itemID == item.id } } ?? [] }
    private var needsName: Bool { kind == .medication && name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        Form {
            Section {
                Label(kind.guidance, systemImage: kind.symbol)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if kind == .medication {
                Section("Medicine") {
                    TextField("Name, like Apoquel", text: $name)
                    TextField("Dose, like 1 tablet with food", text: $dose)
                }
            } else {
                Section("Name (optional)") {
                    TextField(kind.title, text: $name)
                }
            }
            Section {
                Picker("How often", selection: $everyHours) {
                    ForEach(choices, id: \.self) { hours in
                        Text(CareFormat.every(hours) + (hours == kind.defaultHours && kind != .medication ? " (vet tip)" : ""))
                            .tag(hours)
                    }
                }
                Toggle("Remind me", isOn: $reminds)
                if reminds && everyHours >= 24 {
                    DatePicker("At", selection: $remindTime, displayedComponents: .hourAndMinute)
                }
            } footer: {
                Text(everyHours < 24
                     ? "Reminds you that many hours after the last time it was given."
                     : "Reminds you on the day it's due. Turn on Care and medicine in Settings, Reminders, if it's off.")
            }
            if item == nil {
                Section {
                    Toggle(kind == .medication ? "Already gave a dose" : "Done it recently", isOn: $doneBefore)
                    if doneBefore {
                        DatePicker("Last time", selection: $lastDone, in: ...Date.now,
                                   displayedComponents: everyHours < 24 ? [.date, .hourAndMinute] : [.date])
                    }
                } footer: {
                    Text("So the next one is due at the right time.")
                }
            }
            if let item {
                Section {
                    if kind == .grooming {
                        TextField("Note for this one, like groomer's name", text: $loggingNote)
                    }
                    Button {
                        DataController.shared.logCare(item, note: loggingNote.trimmingCharacters(in: .whitespaces))
                        loggingNote = ""
                    } label: {
                        Label("Mark done now", systemImage: "checkmark.circle.fill")
                    }
                    ForEach(logs.prefix(12)) { log in
                        HStack {
                            Text(log.date.formatted(date: .abbreviated, time: .shortened))
                            if !log.note.isEmpty {
                                Text(log.note).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        .font(.subheadline)
                    }
                    .onDelete { offsets in
                        let shown = Array(logs.prefix(12))
                        for i in offsets { context.delete(shown[i]) }
                        try? context.save()
                        Reminders.reschedule()
                    }
                } header: {
                    Text("History")
                } footer: {
                    Text(logs.isEmpty ? "Nothing yet." : "Swipe left to remove one logged by mistake.")
                }
                Section {
                    if kind == .medication {
                        Toggle("Course finished (stop reminders)", isOn: $paused)
                    }
                    Button("Remove \(item.title)", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [kind.tint, kind.tint.opacity(0.4), .clear]))
        .navigationTitle(item == nil ? (kind == .medication ? "Add medicine" : kind.title) : item!.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }.fontWeight(.bold).disabled(needsName)
            }
        }
        .confirmationDialog("Remove \(item?.title ?? kind.title) and its history?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let item { DataController.shared.deleteCare(item) }
                dismiss()
            }
        }
        .onAppear(perform: load)
    }

    /// The choices, plus whatever is saved if it isn't one of them.
    private var choices: [Int] {
        var list = kind.choices
        if !list.contains(everyHours) { list.append(everyHours) }
        return list.sorted()
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let item else {
            everyHours = kind.defaultHours
            return
        }
        name = item.name
        dose = item.dose
        everyHours = item.everyHours
        reminds = item.reminds
        paused = item.paused
        remindTime = Calendar.current.date(bySettingHour: item.remindMinutes / 60, minute: item.remindMinutes % 60,
                                           second: 0, of: .now) ?? remindTime
    }

    private func save() {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: remindTime)
        let minutes = (parts.hour ?? 9) * 60 + (parts.minute ?? 0)
        let target: CareItem
        if let item {
            target = item
        } else {
            target = CareItem(dogID: dog.id, kind: kind)
            context.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.dose = dose.trimmingCharacters(in: .whitespaces)
        target.everyHours = everyHours
        target.reminds = reminds
        target.remindMinutes = minutes
        target.paused = paused
        if item == nil && doneBefore {
            context.insert(CareLog(item: target, date: lastDone))
        }
        try? context.save()
        Reminders.reschedule()
        dismiss()
    }
}

/// Today card: today's medicines, each with a big check, so it's clear whether it was given.
struct MedsCard: View {
    let dog: Dog
    @Query(sort: \CareItem.createdAt) private var allItems: [CareItem]
    @Query(sort: \CareLog.date, order: .reverse) private var logs: [CareLog]
    @State private var adding = false
    @State private var editing: CareItem?

    private var meds: [CareItem] { allItems.filter { $0.dogID == dog.id && $0.kind == .medication && !$0.paused } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CareCardHeader(title: "Medicine", symbol: "pills.fill", tint: .lokiMint) { adding = true }
            if meds.isEmpty {
                Text("Add \(dog.name)'s medicine with +. Check it off each time, so nobody gives it twice.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(meds) { item in
                    CareRow(item: item, logs: logs) { editing = item }
                }
            }
        }
        .padding(16)
        .glassCard(radius: 24)
        .sheet(isPresented: $adding) { NavigationStack { CareEditView(dog: dog, item: nil, kind: .medication) } }
        .sheet(item: $editing) { item in NavigationStack { CareEditView(dog: dog, item: item, kind: item.kind) } }
    }
}

/// Today card: nails, teeth and grooming, soonest first.
struct GroomingCard: View {
    let dog: Dog
    @Query(sort: \CareItem.createdAt) private var allItems: [CareItem]
    @Query(sort: \CareLog.date, order: .reverse) private var logs: [CareLog]
    @State private var adding: CareKind?
    @State private var editing: CareItem?
    @State private var choosing = false

    private var items: [CareItem] {
        allItems.filter { $0.dogID == dog.id && $0.kind != .medication && !$0.paused }
            .sorted { CareSchedule.nextDue($0, in: logs) < CareSchedule.nextDue($1, in: logs) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CareCardHeader(title: "Grooming and care", symbol: "bubbles.and.sparkles.fill", tint: .lokiLilac) { choosing = true }
            if items.isEmpty {
                Text("Track nail trims, teeth brushing and grooming. LOKI starts with what vets suggest and reminds you.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(items) { item in
                    CareRow(item: item, logs: logs) { editing = item }
                }
            }
        }
        .padding(16)
        .glassCard(radius: 24)
        .confirmationDialog("Keep track of", isPresented: $choosing, titleVisibility: .visible) {
            ForEach([CareKind.nails, .teeth, .grooming]) { kind in
                Button(kind.title) { adding = kind }
            }
        }
        .sheet(item: $adding) { kind in NavigationStack { CareEditView(dog: dog, item: nil, kind: kind) } }
        .sheet(item: $editing) { item in NavigationStack { CareEditView(dog: dog, item: item, kind: item.kind) } }
    }
}

private struct CareCardHeader: View {
    let title: String
    let symbol: String
    let tint: Color
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.bold))
            Spacer(minLength: 0)
            Button(action: onAdd) {
                Image(systemName: "plus").font(.subheadline.weight(.bold))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .glassOrb()
            .accessibilityLabel("Add")
        }
        .foregroundStyle(tint)
    }
}
