import SwiftUI

/// Share your dogs with a partner, family member or dog walker.
struct HouseholdView: View {
    @State private var sync = HouseholdSync.shared
    @AppStorage("walkerName") private var name = ""
    @State private var working = false
    @State private var confirmLeave = false
    @State private var pastedLink = ""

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
                TextField("Paste an invite link", text: $pastedLink)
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
                Text("Tapping the link on this iPhone works too.")
            }
        }
    }

    private func sharingSection(_ invite: URL) -> some View {
        Group {
            Section {
                ShareLink(item: invite,
                          subject: Text("Join our dogs on LOKI"),
                          message: Text("Tap this on your iPhone to join our dogs on LOKI.")) {
                    Label("Invite someone", systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text("Anyone with this link can join, so only send it to people you trust.")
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
