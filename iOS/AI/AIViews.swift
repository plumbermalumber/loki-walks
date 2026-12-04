import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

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
                    point("doc.viewfinder", "Scan a vet paper, fill the profile",
                          "Scan a visit summary or paste a vet email. LOKI picks out vaccines, meds, allergies and contacts for you to check.")
                    point("sparkles", "Ask LOKI", "Say it your way, like \"rabies shot May 2\". LOKI fills in the right spots for you to check.")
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
            Text("Optional. Fills a profile from a scanned vet paper or pasted notes, and explains charts in plain words. Runs only on this iPhone with Apple Intelligence. Nothing is uploaded, and nothing is saved until you check it. Turn this off and every AI button disappears.")
        }
        .glassRows()
    }
}

/// Fill in a profile from a vet paper (scanned or a photo), typed or pasted notes, or tidy the
/// health notes already there. Everything is read on this iPhone. Each suggestion gets a switch,
/// and nothing is saved until the person taps the big Add button.
struct AIFillView: View {
    let current: DogDraft
    let dogName: String
    /// The suggestions, the keys the person kept, and the paper photo to keep with the record (if they chose to).
    let onUse: (DogDraft, Set<String>, Data?) -> Void

    enum Source: String, Identifiable {
        case scan, photo, file, notes, tidy
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var source: Source?
    @State private var notes = ""
    @State private var paperText = ""
    @State private var pages: [UIImage] = []
    @State private var photoItem: PhotosPickerItem?
    @State private var scanning = false
    @State private var readingPaper = false
    @State private var working = false
    @State private var result: DogDraft?
    @State private var chosen: Set<String> = []
    @State private var problem: String?
    @State private var askKeep = false
    @State private var importing = false

    private var fromPaper: Bool { source == .scan || source == .photo || source == .file }
    private var input: String { fromPaper ? paperText : notes }
    private var truncated: Bool { input.count > LocalAI.paperLimit }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if source == nil {
                    chooser
                } else {
                    sourceHeader
                    if fromPaper { paperSection }
                    if source == .notes { notesSection }
                    if source == .tidy {
                        Text("Fixes typos and repeats in \(dogName)'s health notes. Every fact and dose stays the same.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).foregroundStyle(Color.lokiCoral)
                    }
                    if let result { review(result) }
                }
                privacyNote
            }
            .padding(20)
            .padding(.bottom, 90)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(GlowBackground(colors: [.lokiLilac, .lokiSky, .lokiMint]))
        .navigationTitle("Fill in with AI")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            if source != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Start over") { withAnimation(.snappy) { reset() } }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { if source != nil { bigButton } }
        .fullScreenCover(isPresented: $scanning) {
            DocumentScanner { images in Task { await take(images) } }.ignoresSafeArea()
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            withAnimation(.snappy) { source = .photo }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let small = DogEditView.shrink(data, maxSide: 2400), let image = UIImage(data: small) {
                    await take([image])
                }
            }
        }
        // Files you pick are opened for this one read only. LOKI can't see anything else in Files.
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .image]) { outcome in
            guard case .success(let url) = outcome else { return }
            Task {
                withAnimation { readingPaper = true; result_reset() }
                let opened = await PaperReader.open(url)
                withAnimation {
                    pages = opened.pages
                    paperText = opened.text
                    readingPaper = false
                }
            }
        }
        .confirmationDialog("Keep a copy of this paper?", isPresented: $askKeep, titleVisibility: .visible) {
            Button("Keep it with the photo") { finish(keepRecord: true, keepPhoto: true) }
            Button("Keep the notes, not the photo") { finish(keepRecord: true, keepPhoto: false) }
            Button("Don't keep a copy") { finish(keepRecord: false, keepPhoto: false) }
        } message: {
            Text("It goes in \(dogName)'s Vet records, on this iPhone and in your own iCloud. You can delete it any time.")
        }
    }

    // MARK: Step 1: pick a source

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What should LOKI read?").font(.title2.weight(.heavy))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                if DocumentScanner.isAvailable {
                    tile(.scan, "doc.viewfinder", "Scan a vet paper", "Visit summary, invoice, vaccine card")
                }
                tile(.photo, "photo.on.rectangle", "Choose a photo", "A picture of a vet paper")
                tile(.file, "doc.richtext", "Open a PDF", "A visit summary, lab results or invoice from email or Files")
                tile(.notes, "sparkles", "Ask LOKI", "Tell it in your own words, or paste a vet email")
            }
        }
    }

    @ViewBuilder
    private func tile(_ kind: Source, _ symbol: String, _ title: String, _ detail: String) -> some View {
        let label = VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol).font(.title2.weight(.semibold)).foregroundStyle(Color.lokiLilac)
            Text(title).font(.headline).foregroundStyle(.primary)
            Text(detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
        .padding(14)
        .glassCard(radius: 22)
        .contentShape(Rectangle())

        if kind == .photo {
            PhotosPicker(selection: $photoItem, matching: .images) { label }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
        } else {
            Button {
                withAnimation(.snappy) { source = kind }
                if kind == .scan { scanning = true }
                if kind == .file { importing = true }
            } label: { label }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
        }
    }

    private var sourceHeader: some View {
        let (symbol, title): (String, String) = {
            switch source {
            case .scan: return ("doc.viewfinder", "Scan a vet paper")
            case .photo: return ("photo.on.rectangle", "Photo of a vet paper")
            case .file: return ("doc.richtext", "A vet PDF or file")
            case .notes: return ("sparkles", "Ask LOKI")
            default: return ("wand.and.stars", "Tidy health notes")
            }
        }()
        return Label(title, systemImage: symbol).font(.title3.weight(.heavy)).foregroundStyle(Color.lokiLilac)
    }

    // MARK: Step 2: the input

    @ViewBuilder
    private var paperSection: some View {
        if readingPaper {
            HStack(spacing: 10) {
                ProgressView()
                Text("Reading the words on this iPhone...").font(.subheadline).foregroundStyle(.secondary)
            }
        } else if pages.isEmpty {
            if source == .scan {
                Button { scanning = true } label: { Label("Open the scanner", systemImage: "doc.viewfinder") }
                    .buttonStyle(TintedButtonStyle(tint: .lokiLilac))
            } else if source == .file {
                Button { importing = true } label: { Label("Choose a PDF or file", systemImage: "doc.richtext") }
                    .buttonStyle(TintedButtonStyle(tint: .lokiLilac))
            } else {
                PhotosPicker(selection: $photoItem, matching: .images) { Label("Choose a photo", systemImage: "photo") }
                    .buttonStyle(TintedButtonStyle(tint: .lokiLilac))
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { item in
                        Image(uiImage: item.element).resizable().scaledToFill()
                            .frame(width: 84, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.15)))
                    }
                }
            }
            .accessibilityLabel("\(pages.count) page\(pages.count == 1 ? "" : "s")")
            if paperText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Couldn't find any words. Try again with more light, flat paper and the whole page in view.")
                    .font(.footnote).foregroundStyle(Color.lokiCoral)
            } else {
                DisclosureGroup {
                    TextField("", text: $paperText, axis: .vertical)
                        .font(.footnote.monospaced())
                        .lineLimit(4...14)
                } label: {
                    Text("What LOKI read (\(wordCount(paperText)) words). Tap to check or fix.")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(14)
                .glassCard(radius: 18)
            }
        }
        if truncated { longNote }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Biscuit, 4 year old beagle mix, 28 lb, allergic to chicken, Apoquel 16mg once a day. Vet: Dr. Kim, 555 0100...",
                      text: $notes, axis: .vertical)
                .lineLimit(5...12)
                .padding(14)
                .glassCard(radius: 18)
            Text("To paste, touch and hold in the box, then tap Paste.").font(.caption).foregroundStyle(.secondary)
            if truncated { longNote }
        }
    }

    private var longNote: some View {
        Label("That's a lot of text. LOKI reads about the first \(wordCount(String(input.prefix(LocalAI.paperLimit)))) words. Do the rest in a second go.",
              systemImage: "scissors")
            .font(.caption).foregroundStyle(Color.lokiPeach)
    }

    // MARK: Step 3: check the suggestions

    private func review(_ draft: DogDraft) -> some View {
        let fields = draft.fields
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Check these").font(.title3.weight(.heavy))
                Spacer()
                AIBadge()
            }
            if fields.isEmpty {
                Text("Nothing to fill in from that. Try a clearer photo or a little more detail.").foregroundStyle(.secondary)
            }
            ForEach(fields) { field in
                Toggle(isOn: binding(field.key)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(field.label).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(field.value).font(.subheadline)
                        if let before = before(field.key), !before.isEmpty, before != field.value {
                            Text("Replaces: \(before)").font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
                .tint(.lokiLilac)
                .padding(12)
                .glassCard(radius: 16)
            }
            if let appointment = draft.nextAppointment {
                AppointmentCard(date: appointment, hasTime: draft.nextAppointmentHasTime,
                                dogName: dogName, clinic: draft.vetName)
            }
            Text("AI can make mistakes. Switch off anything that's wrong. It only copies what's written and never gives medical advice.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var privacyNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Read on this iPhone, never uploaded", systemImage: "lock.shield.fill")
                .font(.subheadline.weight(.bold)).foregroundStyle(Color.lokiMint)
            Text("The camera reading and the AI both run on this iPhone with Apple's built-in tools. LOKI doesn't collect, see, keep or sell any of it. Only what you add is saved, on this iPhone and in your own iCloud.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 18)
    }

    // MARK: The big button

    private var bigButton: some View {
        Group {
            if let result {
                Button {
                    if fromPaper && chosen.contains("visit") && !pages.isEmpty { askKeep = true } else { finish(keepRecord: chosen.contains("visit"), keepPhoto: false) }
                } label: {
                    Label(chosen.isEmpty ? "Pick something to add" : "Add to \(dogName.isEmpty ? "the" : "\(dogName)'s") profile", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(TintedButtonStyle(tint: .lokiMint))
                .disabled(chosen.isEmpty || result.fields.isEmpty)
            } else {
                Button { Task { await run() } } label: {
                    HStack(spacing: 8) {
                        if working { ProgressView().tint(.white) } else { Image(systemName: "sparkles") }
                        Text(working ? "Reading..." : (source == .tidy ? "Tidy them up" : "Read it"))
                    }
                }
                .buttonStyle(TintedButtonStyle(tint: .lokiLilac))
                .disabled(working || readingPaper || (source != .tidy && input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial.opacity(0.6))
    }

    // MARK: Work

    private func take(_ images: [UIImage]) async {
        withAnimation { readingPaper = true; pages = images; result = nil; problem = nil }
        let text = await PaperReader.text(in: images)
        withAnimation { paperText = text; readingPaper = false }
    }

    private func run() async {
        working = true
        problem = nil
        defer { working = false }
        do {
            let draft: DogDraft
            switch source {
            case .tidy: draft = try await LocalAI.tidy(current)
            case .notes: draft = try await LocalAI.readNotes(String(notes.prefix(LocalAI.paperLimit)))
            default: draft = try await LocalAI.readPaper(paperText)
            }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                result = draft
                chosen = Set(draft.fields.map(\.key))
            }
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "That didn't work. Try again, or with less text."
        }
    }

    private func finish(keepRecord: Bool, keepPhoto: Bool) {
        guard let result else { return }
        var keys = chosen
        if !keepRecord { keys.remove("visit") }
        let photo = keepRecord && keepPhoto ? PaperReader.combine(pages) : nil
        onUse(result, keys, photo)
        dismiss()
    }

    private func result_reset() { result = nil; problem = nil }

    private func reset() {
        source = nil; notes = ""; paperText = ""; pages = []; photoItem = nil
        result = nil; chosen = []; problem = nil
    }

    private func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    private func binding(_ key: String) -> Binding<Bool> {
        Binding(get: { chosen.contains(key) },
                set: { on in withAnimation(.snappy) { if on { chosen.insert(key) } else { chosen.remove(key) } } })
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
