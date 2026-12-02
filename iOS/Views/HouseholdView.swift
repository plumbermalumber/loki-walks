import SwiftUI
import CoreImage.CIFilterBuiltins

/// Share your dogs with a partner, family member or dog walker.
struct HouseholdView: View {
    @State private var sync = HouseholdSync.shared
    @AppStorage("walkerName") private var name = ""
    @State private var working = false
    @State private var confirmLeave = false
    @State private var pastedLink = ""
    @State private var copied = false

    var body: some View {
        Form {
            if !sync.isConfigured {
                Section {
                    Text("Sharing isn't switched on in this version of LOKI yet.")
                        .foregroundStyle(.secondary)
                }
            } else if let invite = sync.inviteURL {
                sharingSection(invite)
            } else {
                startSection
            }

            if let problem = sync.problem {
                Section { Text(problem).font(.footnote).foregroundStyle(Color.lokiCoral) }
            }

            Section {
                Label("No accounts or passwords.", systemImage: "person.crop.circle.badge.xmark")
                Label("Everything shared is locked on your phone before it leaves. Our sync server only ever holds scrambled data it can't read.", systemImage: "lock.fill")
                Label("The key to unlock it lives only in the invite link and on your phones.", systemImage: "key.fill")
                Label("Stop sharing anytime. Your data stays on your iPhone.", systemImage: "hand.raised.fill")
            } header: {
                Text("How sharing stays private")
            }
            .font(.subheadline)
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiSky, .lokiMint, .lokiLilac]))
        .navigationTitle("Household")
        .task { await sync.syncNow() }
        .confirmationDialog("Stop sharing on this iPhone? Your dogs and history stay here; you just stop getting updates.",
                            isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Stop sharing", role: .destructive) { Task { await sync.leave() } }
        }
    }

    private var startSection: some View {
        Group {
            Section {
                TextField("Your name (so they know who walked)", text: $name)
                Button {
                    working = true
                    Task { await sync.startSharing(name: name); working = false }
                } label: {
                    Label(working ? "Setting up…" : "Start sharing", systemImage: "person.2.fill")
                }
                .disabled(working)
            } header: {
                Text("Share with your household")
            } footer: {
                Text("Your partner, family or dog walker can track walks and see everything, from their own iPhone and watch.")
            }
            Section {
                // One tap if the link was copied from a text or email.
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first?.trimmingCharacters(in: .whitespacesAndNewlines),
                          let url = URL(string: text) else { return }
                    Task { @MainActor in
                        working = true
                        _ = await sync.join(url, name: name)
                        working = false
                    }
                }
                .disabled(working)
                TextField("Or paste an invite link here", text: $pastedLink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Join") {
                    guard let url = URL(string: pastedLink.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
                    working = true
                    Task { await sync.join(url, name: name); working = false }
                }
                .disabled(pastedLink.isEmpty || working)
            } header: {
                Text("Got an invite?")
            } footer: {
                Text("Easiest: scan their QR code with your iPhone Camera, or tap the link they sent you. Either one opens LOKI and joins.")
            }
        }
    }

    private func sharingSection(_ invite: URL) -> some View {
        Group {
            Section {
                // Easiest in person: they point their iPhone camera here and tap "Open in LOKI".
                if let code = QRCode.image(for: invite.absoluteString) {
                    VStack(spacing: 10) {
                        Image(uiImage: code)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 200, height: 200)
                            .padding(12)
                            .background(.white, in: RoundedRectangle(cornerRadius: 18))
                            .accessibilityLabel("Invite QR code")
                        Text("Next to them? Have them open the Camera on their iPhone, point it here, and tap Open in LOKI.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                // Not together: text or email it.
                ShareLink(item: invite,
                          subject: Text("Join our dogs on LOKI"),
                          message: Text("Join our dogs on LOKI. Open this on your iPhone (LOKI needs to be installed first):")) {
                    Label("Text or email the invite", systemImage: "paperplane.fill")
                }
                Button {
                    UIPasteboard.general.url = invite
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                } label: {
                    Label(copied ? "Copied" : "Copy invite link", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
            } header: {
                Text("Invite someone")
            } footer: {
                Text("Anyone with this code or link can join, so only share it with people you trust.")
            }
            Section("Who's in") {
                if sync.members.isEmpty {
                    Text("Just you so far.").foregroundStyle(.secondary)
                }
                ForEach(sync.members) { member in
                    Label(member.display_name.isEmpty ? "Someone" : member.display_name, systemImage: "person.fill")
                }
            }
            Section {
                HStack {
                    Text("Last synced")
                    Spacer()
                    if sync.isSyncing {
                        ProgressView()
                    } else {
                        Text(sync.lastSynced.map { $0.formatted(.relative(presentation: .named)) } ?? "Not yet")
                            .foregroundStyle(.secondary)
                    }
                }
                Button("Sync now") { Task { await sync.syncNow() } }
                Button("Stop sharing", role: .destructive) { confirmLeave = true }
            }
        }
    }
}

/// Turns the invite link into a QR code, made on this iPhone.
enum QRCode {
    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
