import SwiftUI

/// The small label on anything the AI touched, so it's never a surprise.
struct AIBadge: View {
    var body: some View {
        Label("On-device AI", systemImage: "sparkles")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Color.lokiLilac.opacity(0.18), in: Capsule())
            .foregroundStyle(Color.lokiLilac)
    }
}

/// Asked once, the first time LOKI opens with a dog: use the AI helpers or not.
struct AIChoiceView: View {
    @AppStorage(LocalAI.enabledKey) private var enabled = false
    @AppStorage(LocalAI.askedKey) private var asked = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "sparkles")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(Color.lokiLilac)
                    .symbolEffect(.pulse)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                    .accessibilityHidden(true)
                Text("Want a little AI help?").font(.title.weight(.heavy)).frame(maxWidth: .infinity)
                Text("It's completely optional. LOKI works the same without it.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 12) {
                    point("doc.text.magnifyingglass", "Paste notes, fill the profile",
                          "Paste a vet email or type a quick note. LOKI picks out the breed, meds, allergies and contacts for you to check.")
                    point("wand.and.stars", "Tidy health notes", "Fixes typos and repeats, keeps every fact and dose.")
                    point("text.bubble", "Plain-language summaries", "Charts explained in a few sentences. Great with VoiceOver.")
                    point("lock.iphone", "Stays on this iPhone",
                          "Runs on Apple Intelligence on this iPhone. Nothing is uploaded, and nothing is saved until you tap Use.")
                }
                .padding(16)
                .glassCard()

                Text(LocalAI.statusText).font(.caption).foregroundStyle(.secondary)

                Button {
                    enabled = true
                    asked = true
                    dismiss()
                } label: {
                    Label("Turn on AI helpers", systemImage: "sparkles")
                }
                .buttonStyle(TintedButtonStyle(tint: .lokiLilac))

                Button("No thanks") {
                    enabled = false
                    asked = true
                    dismiss()
                }
                .font(.headline)
                .frame(maxWidth: .infinity)

                Text("You can change this any time in Settings, under AI helpers.")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(24)
        }
        .background(GlowBackground(colors: [.lokiLilac, .lokiSky, .lokiMint]))
        .interactiveDismissDisabled()
    }

    private func point(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Color.lokiLilac).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.bold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The Settings switch for the AI helpers. Off means off: no AI buttons anywhere.
struct AISettingsSection: View {
    @AppStorage(LocalAI.enabledKey) private var enabled = false

    var body: some View {
        Section {
            Toggle(isOn: $enabled) {
                Label("AI helpers", systemImage: "sparkles")
            }
            if enabled {
                Text(LocalAI.statusText).font(.caption).foregroundStyle(LocalAI.isAvailable ? Color.lokiMint : Color.secondary)
            }
        } header: {
            Text("AI")
        } footer: {
            Text("Optional. Fills a profile from pasted notes, tidies health notes, and explains charts in plain words. Runs only on this iPhone with Apple Intelligence. Nothing is uploaded, and nothing is saved until you check it. Turn this off and every AI button disappears.")
        }
    }
}

/// Paste notes and let the on-device AI fill in the profile, or tidy the health notes already there.
/// Shows each suggestion with a switch, so the person picks exactly what to use.
struct AIFillView: View {
    let current: DogDraft
    let onUse: (DogDraft, Set<String>) -> Void

    enum Mode: String, CaseIterable, Identifiable {
        case notes, tidy
        var id: String { rawValue }
        var title: String { self == .notes ? "Paste notes" : "Tidy health notes" }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .notes
    @State private var notes = ""
    @State private var working = false
    @State private var result: DogDraft?
    @State private var chosen: Set<String> = []
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                Picker("What to do", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: mode) { _, _ in result = nil; problem = nil }
            } footer: {
                Text(mode == .notes
                     ? "Paste a vet email, an adoption record, or just type what you know. Nothing is saved until you tap Use."
                     : "Fixes typos and repeats in the health notes. Every fact and dose stays the same.")
            }

            if mode == .notes {
                Section("Your notes") {
                    TextField("Biscuit, 4 year old beagle mix, 28 lb, allergic to chicken, Apoquel 16mg once a day. Vet: Dr. Kim, 555 0100...",
                              text: $notes, axis: .vertical)
                        .lineLimit(5...12)
                    PasteButton(payloadType: String.self) { strings in
                        if let text = strings.first { notes = text }
                    }
                }
            }

            Section {
                Button {
                    Task { await run() }
                } label: {
                    HStack {
                        Label(mode == .notes ? "Read my notes" : "Tidy them up", systemImage: "sparkles")
                        Spacer()
                        if working { ProgressView() }
                    }
                }
                .disabled(working || (mode == .notes && notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                if let problem {
                    Text(problem).font(.footnote).foregroundStyle(Color.lokiCoral)
                }
            }

            if let result {
                let fields = result.fields
                Section {
                    if fields.isEmpty {
                        Text("Nothing to fill in from that. Try adding a little more detail.").foregroundStyle(.secondary)
                    }
                    ForEach(fields) { field in
                        Toggle(isOn: binding(field.key)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(field.label).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Text(field.value)
                                if let before = before(field.key), !before.isEmpty, before != field.value {
                                    Text("Replaces: \(before)").font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                        }
                    }
                } header: {
                    HStack { Text("Check these"); Spacer(); AIBadge() }
                } footer: {
                    Text("AI can make mistakes. Switch off anything that's wrong.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiLilac, .lokiSky, .lokiMint]))
        .navigationTitle("Fill in with AI")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Use") {
                    if let result { onUse(result, chosen) }
                    dismiss()
                }
                .fontWeight(.bold)
                .disabled(result == nil || chosen.isEmpty)
            }
        }
    }

    private func run() async {
        working = true
        problem = nil
        defer { working = false }
        do {
            let draft = mode == .notes ? try await LocalAI.readNotes(notes) : try await LocalAI.tidy(current)
            withAnimation {
                result = draft
                chosen = Set(draft.fields.map(\.key))
            }
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "That didn't work. Try again, or with shorter notes."
        }
    }

    private func binding(_ key: String) -> Binding<Bool> {
        Binding(get: { chosen.contains(key) },
                set: { on in if on { chosen.insert(key) } else { chosen.remove(key) } })
    }

    /// What's in the profile now, to show what a suggestion would replace.
    private func before(_ key: String) -> String? {
        current.fields.first { $0.key == key }?.value
    }
}

/// A plain-language summary of a chart, written on this iPhone. Only shows when AI is on.
struct AISummaryCard: View {
    let facts: String
    @AppStorage(LocalAI.enabledKey) private var enabled = false
    @State private var text: String?
    @State private var working = false

    var body: some View {
        if enabled && LocalAI.isAvailable {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("In plain words").font(.headline)
                    Spacer()
                    AIBadge()
                }
                if let text {
                    Text(text).font(.subheadline)
                } else {
                    Button {
                        Task {
                            working = true
                            text = (try? await LocalAI.summarize(facts: facts)) ?? "Couldn't write a summary right now."
                            working = false
                        }
                    } label: {
                        HStack {
                            Label("Explain this chart", systemImage: "text.bubble")
                            if working { ProgressView().padding(.leading, 4) }
                        }
                    }
                    .disabled(working)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .glassCard(radius: 28)
            .onChange(of: facts) { _, _ in text = nil }
        }
    }
}
