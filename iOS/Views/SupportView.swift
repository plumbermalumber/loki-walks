import SwiftUI
import PhotosUI
import MessageUI

/// Help, feedback, bug reports, and LOKI's promise about your data and AI.
struct SupportView: View {
    var showsDone = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Talk to a human").font(.title2.weight(.heavy))
                    Text("LOKI is made by a small team. Every message is read by a person, not a bot.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .listRowBackground(Color.clear)
            }
            .glassRows()

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Your data, plainly", systemImage: "lock.shield.fill")
                        .font(.headline).foregroundStyle(Color.lokiMint)
                    Text("Where it's stored: on this iPhone, your Apple Watch, and your own private iCloud. Not on our servers.")
                    Text("What we control: nothing about your dogs. The only thing we run is the household sharing relay, and it only ever holds scrambled data that we can't read.")
                    Text("What we never do: collect, see, sell or share your data. No accounts, no ads, no tracking.")
                    Text("AI: off unless you turn it on, and then it runs only on this iPhone. Switch it off any time in Settings.")
                }
                .font(.subheadline)
                .padding(.vertical, 4)
            }
            .glassRows()

            Section {
                NavigationLink { SiriGuideView() } label: {
                    Label("Using LOKI with Siri", systemImage: "mic.fill")
                }
            } header: {
                Text("Hands free")
            } footer: {
                Text("Log walks, pees and poops by voice, on your iPhone or Apple Watch.")
            }
            .glassRows()

            Section {
                NavigationLink { FeedbackView(kind: .idea) } label: {
                    Label("Send feedback or an idea", systemImage: "lightbulb.fill")
                }
                NavigationLink { FeedbackView(kind: .bug) } label: {
                    Label("Report a bug", systemImage: "ladybug.fill")
                }
            } header: {
                Text("Feedback")
            } footer: {
                Text("You see exactly what's sent before it goes, and nothing is sent unless you press Send.")
            }
            .glassRows()

            Section {
                NavigationLink { PromiseView() } label: {
                    Label("Our privacy promise", systemImage: "lock.shield.fill")
                }
                NavigationLink { PromiseView(focusAI: true) } label: {
                    Label("How AI works in LOKI", systemImage: "sparkles")
                }
            } header: {
                Text("Your data")
            } footer: {
                Text("Short version: it's yours, it stays on your devices, and we never see it, collect it or sell it.")
            }
            .glassRows()

            Section {
                NavigationLink { AboutView() } label: { Label("About LOKI", systemImage: "pawprint.circle.fill") }
            }
            .glassRows()

            Section {
                Text("LOKI \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .glassRows()
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiSky, .lokiLilac, .lokiMint]))
        .navigationTitle("Help")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsDone {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) }
            }
        }
    }
}

/// Everything LOKI does and doesn't do with your information, in plain words.
struct PromiseView: View {
    var focusAI = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Your dog's life is your business.").font(.title.weight(.heavy))
                    Text("Lots of apps quietly collect what you do. LOKI doesn't, and here's exactly how it works, so you don't have to take our word for it.")
                        .font(.subheadline).foregroundStyle(.secondary)

                    card("Where your data lives", "internaldrive.fill", [
                        "On your iPhone and Apple Watch.",
                        "In your own private iCloud, if iCloud is on, so a new iPhone gets it back. Apple encrypts it, and we can't open it.",
                        "If you share with your household or a sitter, it's locked on your phone first, names included. The server only ever holds scrambled data it can't read, under a random ID with no name or email. The key travels only in your invite link."
                    ])
                    card("What we never do", "hand.raised.fill", [
                        "We don't collect your data. We don't have a copy of it.",
                        "We don't sell anything. Not your data, not ads, not your attention.",
                        "No sign-up, no tracking, no analytics, no ads, and no third-party code that reports on you.",
                        "Your location is used only during a walk, to measure distance, and it never leaves your devices."
                    ])
                    card("AI, only if you want it", "sparkles", [
                        "AI is off unless you turn it on. LOKI asks once, and the switch is in Settings.",
                        "It runs on this iPhone using Apple Intelligence. Your notes and photos are read on the phone and are never uploaded, not to us and not to anyone else.",
                        "It only reads and sorts what you give it. It fills fields for you to check, and nothing is saved until you tap Add.",
                        "It's labeled with a sparkle everywhere it appears, so it's never hidden.",
                        "It isn't a vet. It describes what's in your logs and papers, and never diagnoses or gives medical advice. It can make mistakes."
                    ])
                    .id("ai")
                    VStack(alignment: .leading, spacing: 10) {
                        Link(destination: Legal.privacyURL) { Label("Full privacy policy", systemImage: "doc.text") }
                        NavigationLink { TermsView() } label: { Label("Terms of use", systemImage: "checkmark.shield") }
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .glassCard(radius: 22)
                    card("You're in charge", "person.fill.checkmark", [
                        "Delete a dog to remove their profile from LOKI.",
                        "Delete LOKI to remove everything from this iPhone. To remove the iCloud copy too, use Settings, your name, iCloud, Manage Storage, LOKI.",
                        "Stop household sharing any time, and remove anyone who shouldn't have access."
                    ])
                }
                .padding(20)
            }
            .onAppear { if focusAI { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { withAnimation { proxy.scrollTo("ai", anchor: .top) } } } }
        }
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiLilac]))
        .navigationTitle(focusAI ? "How AI works" : "Privacy promise")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func card(_ title: String, _ symbol: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol).font(.headline).foregroundStyle(Color.lokiMint)
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Color.lokiMint).padding(.top, 3)
                        .accessibilityHidden(true)
                    Text(line).font(.subheadline)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard(radius: 24)
    }
}

/// Write feedback or a bug report. You see everything before it's sent.
struct FeedbackView: View {
    enum Kind { case idea, bug }
    let kind: Kind

    @State private var message = ""
    @State private var steps = ""
    @State private var includeDevice = true
    @State private var photoItem: PhotosPickerItem?
    @State private var screenshot: Data?
    @State private var composing = false
    @State private var copied = false

    private var subject: String { kind == .bug ? "LOKI bug report" : "LOKI feedback" }

    private var deviceInfo: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return "LOKI \(version) (\(build)) · \(UIDevice.current.model) · iOS \(UIDevice.current.systemVersion)"
    }

    /// Exactly what will be sent.
    private var messageText: String {
        var parts = [message.trimmingCharacters(in: .whitespacesAndNewlines)]
        if kind == .bug, !steps.trimmingCharacters(in: .whitespaces).isEmpty { parts.append("Steps:\n\(steps)") }
        if includeDevice { parts.append(deviceInfo) }
        return parts.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    var body: some View {
        Form {
            Section(kind == .bug ? "What went wrong?" : "What's on your mind?") {
                TextField(kind == .bug ? "The walk timer froze when..." : "It would be great if...", text: $message, axis: .vertical)
                    .lineLimit(4...10)
            }
            .glassRows()
            if kind == .bug {
                Section("How can we see it happen? (optional)") {
                    TextField("1. Open Today  2. Tap...", text: $steps, axis: .vertical).lineLimit(2...6)
                }
                .glassRows()
            }
            Section {
                PhotosPicker(selection: $photoItem, matching: .screenshots) {
                    Label(screenshot == nil ? "Add a screenshot" : "Change screenshot", systemImage: "photo.badge.plus")
                }
                if let screenshot, let image = UIImage(data: screenshot) {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 180).clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Toggle("Include app version and iPhone model", isOn: $includeDevice)
            } footer: {
                Text(includeDevice ? "Adds: \(deviceInfo). Nothing else about you or your dogs is included." : "Nothing about you or your dogs is included.")
            }
            .glassRows()

            Section {
                if FeatureFlags.supportURL(subject: subject) != nil && MFMailComposeViewController.canSendMail() {
                    Button { composing = true } label: { Label("Review and send", systemImage: "paperplane.fill") }
                        .disabled(message.trimmingCharacters(in: .whitespaces).isEmpty)
                } else {
                    Text("While LOKI is in testing, the fastest way to reach us is TestFlight: take a screenshot, open TestFlight, tap LOKI, then Send Beta Feedback. Copy your message below and paste it there.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button {
                        UIPasteboard.general.string = messageText
                        withAnimation { copied = true }
                    } label: {
                        Label(copied ? "Copied" : "Copy my message", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .disabled(message.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .glassRows()
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiSky, .lokiLilac, .lokiMint]))
        .navigationTitle(kind == .bug ? "Report a bug" : "Feedback")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: photoItem) { _, item in
            Task { screenshot = try? await item?.loadTransferable(type: Data.self) }
        }
        .sheet(isPresented: $composing) {
            MailComposer(to: FeatureFlags.supportEmail, subject: subject, body: messageText, attachment: screenshot)
                .ignoresSafeArea()
        }
    }
}

/// Apple's email screen. The person sees and edits everything before sending.
struct MailComposer: UIViewControllerRepresentable {
    let to: String
    let subject: String
    let body: String
    let attachment: Data?
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let mail = MFMailComposeViewController()
        mail.mailComposeDelegate = context.coordinator
        mail.setToRecipients([to])
        mail.setSubject(subject)
        mail.setMessageBody(body, isHTML: false)
        if let attachment { mail.addAttachmentData(attachment, mimeType: "image/png", fileName: "screenshot.png") }
        return mail
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss) }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let dismiss: DismissAction
        init(dismiss: DismissAction) { self.dismiss = dismiss }
        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
            dismiss()
        }
    }
}

/// Where the policies live on the web (the App Store needs the privacy link too).
enum Legal {
    static let privacyURL = URL(string: "https://plumbermalumber.github.io/loki-walks/privacy.html")!
    static let termsURL = URL(string: "https://plumbermalumber.github.io/loki-walks/terms.html")!
}

/// Short, plain terms. The full text is on the web too.
struct TermsView: View {
    private let points: [(String, String)] = [
        ("Not veterinary advice", "LOKI is a log and a helper. Nothing in it, including goals, reminders, forecasts and anything the optional AI writes, is veterinary advice, a diagnosis or a treatment plan. If you're worried about your dog's health, call your vet. In an emergency, call an emergency vet right away."),
        ("AI can be wrong", "The optional AI runs on your iPhone. It only describes what you logged or what a paper says, and it can still make mistakes. Check anything important before you rely on it or share it."),
        ("Estimates are estimates", "Distances, times, pee and poop forecasts and goals are approximate. Don't rely on them for anything safety critical."),
        ("Your data, your call", "Your data stays on your devices and in your own iCloud. If you share it with a household or sitter, you choose who, and you can stop any time."),
        ("Share kindly", "Only share invites and passes with people you trust, and don't use LOKI to track a person without their knowledge."),
        ("As is", "LOKI is provided as is, without warranties. To the extent the law allows, we're not liable for losses from using it. Keep important records, like vaccine papers, somewhere safe too.")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(points, id: \.0) { point in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(point.0).font(.headline)
                        Text(point.1).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .glassCard(radius: 22)
                }
                Link("Read the full terms", destination: Legal.termsURL).font(.subheadline.weight(.semibold))
            }
            .padding(20)
        }
        .background(GlowBackground(colors: [.lokiSky, .lokiLilac, .lokiMint]))
        .navigationTitle("Terms of use")
    }
}
