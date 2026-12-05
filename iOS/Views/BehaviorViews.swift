import SwiftUI
import SwiftData

/// How a dog behaves, in a form a sitter can read in ten seconds: who they get along with,
/// how they are on a leash and at home, what sets them off and what calms them down.
/// Saved on the dog (Dog.behaviorRaw) and shared with the household and sitters.
struct BehaviorProfile: Codable, Equatable {
    var dogs = ""
    var kids = ""
    var cats = ""
    var strangers = ""
    var leash = ""
    var recall = ""
    var alone = ""
    var crate = ""
    var triggers = ""
    var commands = ""
    var fears = ""
    var guarding = ""
    var calming = ""
    var escape = ""

    static let getsAlong = ["Yes", "No", "Not sure"]
    static let leashChoices = ["Calm", "Pulls", "Reactive"]
    static let recallChoices = ["Reliable", "Sometimes", "Keep on leash"]
    static let aloneChoices = ["Fine alone", "Gets anxious", "Can't be left"]
    static let crateChoices = ["Crate trained", "No crate"]

    init() {}

    init(raw: String) {
        guard let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(BehaviorProfile.self, from: data) else { return }
        self = decoded
    }

    var raw: String {
        guard self != BehaviorProfile(), let data = try? JSONEncoder().encode(self) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// Plain lines for the care sheet and the vet report, leaving out anything not filled in.
    var lines: [String] {
        var out: [String] = []
        let along = [("dogs", dogs), ("kids", kids), ("cats", cats), ("strangers", strangers)]
        let yes = along.filter { $0.1 == "Yes" }.map(\.0)
        let no = along.filter { $0.1 == "No" }.map(\.0)
        if !yes.isEmpty { out.append("Good with \(Self.list(yes)).") }
        if !no.isEmpty { out.append("Not good with \(Self.list(no)).") }
        if !leash.isEmpty { out.append("On leash: \(leash.lowercased()).") }
        if !recall.isEmpty { out.append("Recall: \(recall.lowercased()).") }
        if !alone.isEmpty { out.append("Alone: \(alone.lowercased()).") }
        if !crate.isEmpty { out.append("\(crate).") }
        for (title, text) in [("Triggers", triggers), ("Knows", commands), ("Scared of", fears),
                              ("Guards", guarding), ("Calms down with", calming), ("Escape risk", escape)] {
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty { out.append("\(title): \(clean)") }
        }
        return out
    }

    var filledCount: Int { lines.count }

    private static func list(_ items: [String]) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " and " + (items.last ?? "")
    }
}

extension Dog {
    var behaviorProfile: BehaviorProfile {
        get { BehaviorProfile(raw: behaviorRaw) }
        set { behaviorRaw = newValue.raw }
    }

    /// Everything about behavior in one block: the profile, then the free-text notes.
    var behaviorSummary: String {
        var parts = behaviorProfile.lines
        let notes = behavior.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty { parts.append(notes) }
        return parts.joined(separator: "\n")
    }
}

/// What happened, when: good moments and hard ones. Sitters log what they see, owners see patterns.
@Model
final class BehaviorNote {
    var id: UUID = UUID()
    var dogID: UUID = UUID()
    var date: Date = Date()
    var kindRaw: String = "other"
    var note: String = ""
    var by: String = ""

    init(dogID: UUID, kind: BehaviorNoteKind, note: String, date: Date = .now, by: String = "") {
        self.id = UUID()
        self.dogID = dogID
        self.kindRaw = kind.rawValue
        self.note = note
        self.date = date
        self.by = by
    }

    var kind: BehaviorNoteKind { BehaviorNoteKind(rawValue: kindRaw) ?? .other }
}

enum BehaviorNoteKind: String, CaseIterable, Identifiable {
    case win, reactive, anxious, barking, accident, chewing, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .win: return "Good moment"
        case .reactive: return "Reacted"
        case .anxious: return "Anxious"
        case .barking: return "Barking"
        case .accident: return "Accident"
        case .chewing: return "Chewed"
        case .other: return "Other"
        }
    }

    var symbol: String {
        switch self {
        case .win: return "star.fill"
        case .reactive: return "bolt.fill"
        case .anxious: return "cloud.rain.fill"
        case .barking: return "speaker.wave.3.fill"
        case .accident: return "drop.triangle.fill"
        case .chewing: return "shoe.fill"
        case .other: return "note.text"
        }
    }

    var tint: Color {
        switch self {
        case .win: return .lokiButter
        case .reactive: return .lokiCoral
        case .anxious: return .lokiSky
        case .barking: return .lokiPeach
        case .accident: return .lokiLilac
        case .chewing: return .lokiGold
        case .other: return .secondary
        }
    }
}

/// The Behavior card on the dog's page. Saves as you go.
struct BehaviorSection: View {
    let dog: Dog
    @Environment(\.modelContext) private var context
    @Query(sort: \BehaviorNote.date, order: .reverse) private var allNotes: [BehaviorNote]
    @State private var profile = BehaviorProfile()
    @State private var loaded = false
    @State private var adding = false
    @State private var showingAll = false

    private var notes: [BehaviorNote] { allNotes.filter { $0.dogID == dog.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Gets along with") {
                pick("Dogs", BehaviorProfile.getsAlong, $profile.dogs)
                pick("Kids", BehaviorProfile.getsAlong, $profile.kids)
                pick("Cats", BehaviorProfile.getsAlong, $profile.cats)
                pick("Strangers", BehaviorProfile.getsAlong, $profile.strangers)
            }
            group("Out and about") {
                pick("Leash", BehaviorProfile.leashChoices, $profile.leash)
                pick("Recall", BehaviorProfile.recallChoices, $profile.recall)
            }
            group("At home") {
                pick("Alone", BehaviorProfile.aloneChoices, $profile.alone)
                pick("Crate", BehaviorProfile.crateChoices, $profile.crate)
            }
            group("Good to know") {
                text("Triggers", "Bikes, skateboards, the doorbell...", $profile.triggers)
                text("Commands they know", "Sit, stay, leave it, wait at doors...", $profile.commands)
                text("Fears", "Thunder, fireworks, the vacuum...", $profile.fears)
                text("Food and toy guarding", "Growls if you reach for the bowl...", $profile.guarding)
                text("What calms them down", "A chew, the thunder shirt, sitting close...", $profile.calming)
                text("Escape risk", "Slips collars, jumps the fence...", $profile.escape)
            }
            log
        }
        .onAppear {
            guard !loaded else { return }
            profile = dog.behaviorProfile
            loaded = true
        }
        .onChange(of: profile) { _, new in
            guard loaded else { return }
            dog.behaviorProfile = new
            DataController.shared.save()
        }
        .sheet(isPresented: $adding) { BehaviorNoteEditor(dog: dog) }
    }

    // MARK: Log

    private var log: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Behavior log").font(.subheadline.weight(.bold))
                Spacer()
                Button { adding = true } label: {
                    Label("Add", systemImage: "plus.circle.fill").font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.lokiLilac)
            }
            if notes.isEmpty {
                Text("Write down good moments and hard ones: a reaction on a walk, an accident, a new trick. Patterns show up over time, and sitters can see what to expect.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                summaryStrip
                ForEach(showingAll ? notes : Array(notes.prefix(5))) { note in
                    SwipeDeleteRow {
                        context.delete(note)
                        try? context.save()
                    } content: {
                        row(note)
                    }
                }
                if notes.count > 5 {
                    Button(showingAll ? "Show less" : "Show all \(notes.count)") {
                        withAnimation { showingAll.toggle() }
                    }
                    .font(.caption.weight(.semibold))
                }
            }
        }
    }

    /// The last 30 days at a glance: how many of each.
    private var summaryStrip: some View {
        let since = Date().addingTimeInterval(-30 * 86_400)
        let recent = notes.filter { $0.date > since }
        let counts = BehaviorNoteKind.allCases.compactMap { kind -> (BehaviorNoteKind, Int)? in
            let n = recent.filter { $0.kind == kind }.count
            return n > 0 ? (kind, n) : nil
        }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(counts.indices, id: \.self) { i in
                    let kind = counts[i].0
                    let n = counts[i].1
                    Label("\(n)", systemImage: kind.symbol)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(kind.tint)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(kind.tint.opacity(0.14), in: Capsule())
                        .accessibilityLabel("\(n) \(kind.title) in the last 30 days")
                }
            }
        }
        .noTabSwipe()
    }

    private func row(_ note: BehaviorNote) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: note.kind.symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(note.kind.tint)
                .frame(width: 28, height: 28)
                .background(note.kind.tint.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(note.kind.title).font(.subheadline.weight(.semibold))
                    Spacer(minLength: 4)
                    Text(note.date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !note.note.isEmpty {
                    Text(note.note).font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !note.by.isEmpty {
                    Text("By \(note.by)").font(.caption2).foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: Parts

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption.weight(.heavy)).tracking(0.8).foregroundStyle(.secondary)
                .textCase(.uppercase)
            content()
        }
    }

    /// A row of chips. Tap the chosen one again to clear it.
    private func pick(_ title: String, _ choices: [String], _ value: Binding<String>) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
                .frame(width: 78, alignment: .leading)
                .lineLimit(1).minimumScaleFactor(0.8)
            ForEach(choices, id: \.self) { choice in
                let on = value.wrappedValue == choice
                Button {
                    withAnimation(.snappy) { value.wrappedValue = on ? "" : choice }
                } label: {
                    Text(choice)
                        .font(.caption.weight(on ? .bold : .semibold))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(on ? Color.lokiLilac.opacity(0.35) : Color.white.opacity(0.07), in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? Color.lokiLilac.opacity(0.8) : Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(title): \(choice)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: value.wrappedValue)
    }

    private func text(_ title: String, _ hint: String, _ value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            TextField(hint, text: value, axis: .vertical).lineLimit(1...4)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

/// Add one moment to the behavior log.
struct BehaviorNoteEditor: View {
    let dog: Dog
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage("walkerName") private var walkerName = ""
    @State private var kind: BehaviorNoteKind = .win
    @State private var note = ""
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section("What happened") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                        ForEach(BehaviorNoteKind.allCases) { k in
                            Button { kind = k } label: {
                                Label(k.title, systemImage: k.symbol)
                                    .font(.subheadline.weight(kind == k ? .bold : .semibold))
                                    .lineLimit(1).minimumScaleFactor(0.8)
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .foregroundStyle(kind == k ? Color.primary : k.tint)
                                    .background(k.tint.opacity(kind == k ? 0.4 : 0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(kind == k ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("Details (optional)") {
                    TextField("Lunged at a bike on Elm St, settled with a treat", text: $note, axis: .vertical)
                        .lineLimit(2...6)
                    DatePicker("When", selection: $date, in: ...Date.now)
                }
            }
            .scrollContentBackground(.hidden)
            .background(GlowBackground(colors: [kind.tint, .lokiLilac.opacity(0.5), .clear]))
            .navigationTitle("\(dog.name)'s behavior")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let by = walkerName.trimmingCharacters(in: .whitespaces)
                        context.insert(BehaviorNote(dogID: dog.id, kind: kind,
                                                    note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                                                    date: date, by: by))
                        try? context.save()
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
