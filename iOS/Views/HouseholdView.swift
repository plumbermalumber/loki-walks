import SwiftUI
import SwiftData
import CoreImage.CIFilterBuiltins

/// Share your dogs with a partner, family member or dog walker.
struct HouseholdView: View {
    @State private var sync = HouseholdSync.shared
    @AppStorage("walkerName") private var name = ""
    @AppStorage(HouseholdSync.walkNoticeKey) private var walkNotices = true
    @State private var working = false
    @State private var confirmLeave = false
    @State private var pastedLink = ""
    @State private var copied = false
    @State private var removing: HouseholdSync.Member?
    @State private var nearby = NearbyInvite.shared
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]

    var body: some View {
        Form {
            if !sync.isConfigured {
                Section {
                    Text("Sharing isn't switched on in this version of LOKI yet.")
                        .foregroundStyle(.secondary)
                }
                .glassRows()
            } else if let invite = sync.inviteURL {
                sharingSection(invite)
            } else {
                startSection
            }

            if let problem = sync.problem {
                Section { Text(problem).font(.footnote).foregroundStyle(Color.lokiCoral) }
                .glassRows()
            }
            if let problem = PassSync.shared.problem {
                Section { Text(problem).font(.footnote).foregroundStyle(Color.lokiCoral) }
                .glassRows()
            }

            Section {
                Label("No accounts or passwords.", systemImage: "person.crop.circle.badge.xmark")
                Label("Everything shared is locked on your phone before it leaves. Our sync server only ever holds scrambled data it can't read.", systemImage: "lock.fill")
                Label("The key to unlock it lives only in the invite link and on your phones.", systemImage: "key.fill")
                Label("Stop sharing anytime. Your data stays on your iPhone.", systemImage: "hand.raised.fill")
            } header: {
                Text("How sharing stays private")
            }
            .glassRows()
            .font(.subheadline)
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiSky, .lokiMint, .lokiLilac]))
        .navigationTitle("Household")
        .task { await sync.syncNow() }
        .onDisappear { if nearby.mode != .idle && nearby.asking == nil { nearby.stop() } }
        .confirmationDialog("Remove \(removing?.display_name.isEmpty == false ? removing!.display_name : "them")? They'll stop getting updates right away.",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let member = removing { Task { await sync.remove(member) } }
                removing = nil
            }
        }
        .alert("Let \(nearby.asking?.displayName ?? "them") join?",
               isPresented: Binding(get: { nearby.asking != nil }, set: { if !$0 && nearby.asking != nil { nearby.respond(allow: false) } })) {
            Button("Allow") { nearby.respond(allow: true) }
            Button("Not now", role: .cancel) { nearby.respond(allow: false) }
        } message: {
            Text("They'll see and track all your shared dogs. Only allow someone you're standing next to.")
        }
        .alert("Join \(nearby.offer?.displayName ?? "them")?",
               isPresented: Binding(get: { nearby.offer != nil && nearby.asking == nil },
                                    set: { if !$0, let peer = nearby.offer { nearby.decline(peer) } })) {
            Button("Join") { if let peer = nearby.offer { nearby.ask(peer) } }
            Button("Not now", role: .cancel) { if let peer = nearby.offer { nearby.decline(peer) } }
        } message: {
            Text("\(nearby.offer?.displayName ?? "They") is sharing nearby. They'll get a popup to let you in.")
        }
        .alert("You're in!", isPresented: Binding(get: { nearby.joinedFrom != nil }, set: { if !$0 { nearby.joinedFrom = nil } })) {
            Button("OK") { nearby.joinedFrom = nil }
        } message: {
            Text("You joined \(nearby.joinedFrom ?? "them"). Their dogs will show up in a moment.")
        }
        .sensoryFeedback(.success, trigger: nearby.joinedFrom != nil)
        .confirmationDialog(sync.canRemovePeople
                                ? "Stop sharing for everyone? You started this household, so it ends for everyone in it."
                                : "Stop sharing on this iPhone? You'll stop getting their updates, and they'll stop getting yours.",
                            isPresented: $confirmLeave, titleVisibility: .visible) {
            if sync.sharedInDogNames.isEmpty {
                Button("Stop sharing", role: .destructive) { Task { await sync.leave(removeTheirDogs: false) } }
            } else {
                Button("Stop and remove \(DogNames.label(sync.sharedInDogNames))", role: .destructive) {
                    Task { await sync.leave(removeTheirDogs: true) }
                }
                Button("Stop and keep \(DogNames.label(sync.sharedInDogNames))") {
                    Task { await sync.leave(removeTheirDogs: false) }
                }
            }
        } message: {
            Text("Your own dogs and history always stay on this iPhone.")
        }
    }

    private func syncedText(at now: Date) -> String {
        guard let last = sync.lastSynced else { return "Not yet" }
        if now.timeIntervalSince(last) < 60 { return "Just now" }
        return last.formatted(.relative(presentation: .named, unitsStyle: .wide))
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
            .glassRows()
            Section {
                if nearby.mode == .looking {
                    if nearby.found.isEmpty {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Looking… Ask them to tap Share with a phone nearby.").foregroundStyle(.secondary)
                        }
                    }
                    ForEach(nearby.found, id: \.self) { peer in
                        Button {
                            nearby.ask(peer)
                        } label: {
                            Label("Join \(peer.displayName)", systemImage: "person.2.fill")
                        }
                    }
                    Button("Stop looking", role: .cancel) { nearby.stop() }
                } else {
                    Button {
                        nearby.startLooking(name: name)
                    } label: {
                        Label("Join a phone nearby", systemImage: "iphone.radiowaves.left.and.right")
                    }
                }
                if let status = nearby.status, nearby.mode != .looking || !nearby.found.isEmpty {
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }
            } header: {
                Text("Easiest: phone to phone")
            } footer: {
                Text("For joining a household or getting a sitter pass. Stand next to the person who shares. Fill in your name above first so they know it's you.")
            }
            .glassRows()
            Section {
                // One tap if the link was copied from a text or email.
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first?.trimmingCharacters(in: .whitespacesAndNewlines),
                          let url = URL(string: text) else { return }
                    Task { @MainActor in
                        working = true
                        UserDefaults.standard.set(name, forKey: "walkerName")
                        _ = await InviteRouter.open(url)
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
                    Task {
                        UserDefaults.standard.set(name, forKey: "walkerName")
                        await InviteRouter.open(url)
                        working = false
                    }
                }
                .disabled(pastedLink.isEmpty || working)
            } header: {
                Text("Got an invite?")
            } footer: {
                Text("Easiest: scan their QR code with your iPhone Camera, or tap the link they sent you. Either one opens LOKI and joins.")
            }
            .glassRows()
        }
    }

    private func sharingSection(_ invite: URL) -> some View {
        Group {
            Section {
                if nearby.mode == .sharing {
                    if let status = nearby.status {
                        Label(status, systemImage: "antenna.radiowaves.left.and.right")
                            .symbolEffect(.variableColor.iterative, options: .repeating)
                    }
                    Button("Stop", role: .cancel) { nearby.stop() }
                } else {
                    Button {
                        nearby.startSharing(invite, name: name)
                    } label: {
                        Label("Share with a phone nearby", systemImage: "iphone.radiowaves.left.and.right")
                    }
                }
            } header: {
                Text("Easiest: phone to phone")
            } footer: {
                Text("Hold your iPhones close. They tap Join a phone nearby in their LOKI, then you tap Allow. Nothing is sent until you do.")
            }
            .glassRows()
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
            .glassRows()
            Section {
                let mine = dogs.filter { $0.sharedFrom.isEmpty && !$0.isVisiting }
                if mine.isEmpty {
                    Text("No dogs of yours yet.").foregroundStyle(.secondary)
                }
                ForEach(mine) { dog in
                    Toggle(dog.name, isOn: Binding(
                        get: { dog.shareWithHousehold },
                        set: { dog.shareWithHousehold = $0; DataController.shared.save() }))
                }
            } header: {
                Text("Your dogs they can see")
            } footer: {
                Text("Only dogs switched on here are shared, with their walks, weight and shots. New dogs start off. Turning one off takes it off the other phones. It always stays on yours.")
            }
            .glassRows()
            Section {
                if sync.members.isEmpty {
                    Text("Just you so far.").foregroundStyle(.secondary)
                }
                ForEach(sync.members) { member in
                    HStack {
                        Label(member.display_name.isEmpty ? "Someone" : member.display_name, systemImage: "person.fill")
                        if member.user_id == sync.myID {
                            Text("You").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if sync.canRemovePeople && member.user_id != sync.myID {
                            Button("Remove", role: .destructive) { removing = member }
                                .buttonStyle(.borderless)
                        }
                    }
                }
            } header: {
                Text("Who's in")
            } footer: {
                Text(sync.canRemovePeople
                     ? "Removing someone stops their updates right away and old invites stop working. Anything already on their phone stays there, since it's their copy."
                     : "Only the person who started sharing can remove people. You can leave anytime with Stop sharing.")
            }
            .glassRows()
            Section {
                // Already sharing, but a sitter pass is coming: still joinable from here.
                if nearby.mode == .looking {
                    ForEach(nearby.found, id: \.self) { peer in
                        Button { nearby.ask(peer) } label: { Label("Get the pass from \(peer.displayName)", systemImage: "ticket.fill") }
                    }
                    if let status = nearby.status { Text(status).font(.footnote).foregroundStyle(.secondary) }
                    Button("Stop looking", role: .cancel) { nearby.stop() }
                } else if nearby.mode == .idle {
                    Button { nearby.startLooking(name: name) } label: {
                        Label("Join a phone nearby", systemImage: "iphone.radiowaves.left.and.right")
                    }
                }
            } header: {
                Text("Getting a sitter pass?")
            } footer: {
                Text("If someone's lending you their dog, stand next to them and tap this.")
            }
            .glassRows()
            Section {
                HStack {
                    Text("Last synced")
                    Spacer()
                    // Calm: updates once a minute, and the quick background checks don't flash a spinner.
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text(syncedText(at: context.date))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                Toggle("Tell me when someone heads out", isOn: $walkNotices)
                Button("Sync now") { Task { await sync.syncNow() } }
                Button("Stop sharing", role: .destructive) { confirmLeave = true }
            } footer: {
                Text("Changes show up within seconds while LOKI is open. Heads out notices say when someone starts a walk, jog or play.\n\nStop sharing takes this iPhone out of the household (if you started it, it ends for everyone). You choose whether their dogs stay on this iPhone. Your own dogs always stay.")
            }
            .glassRows()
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
