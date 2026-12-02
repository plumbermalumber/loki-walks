import SwiftUI

/// Share tab, Sitter: lend a dog to a sitter who has LOKI. Explains itself in plain words.
struct LendToSitterCard: View {
    let dog: Dog

    @State private var passes = PassSync.shared
    @State private var until = LendToSitterCard.defaultEnd
    @State private var working = false
    @State private var handing: PassSync.Pass?
    @State private var showHow = false
    @State private var newEnd = Date.now

    static var defaultEnd: Date {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: 3, to: .now) ?? .now
        return cal.date(bySettingHour: 18, minute: 0, second: 0, of: day) ?? day
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "house.and.flag.fill").font(.title2).foregroundStyle(Color.lokiMint)
                    .accessibilityHidden(true)
                Text("Lend \(dog.name) to a sitter").font(.headline)
            }
            if let pass = passes.lent(dog.id) {
                active(pass)
            } else {
                Text("Does your sitter have LOKI? Lend them \(dog.name) for the stay.")
                    .font(.subheadline)
                DisclosureGroup("How it works", isExpanded: $showHow) {
                    VStack(alignment: .leading, spacing: 8) {
                        bullet("doc.text.fill", "They get \(dog.name)'s care sheet in their LOKI: food, meds, vet, vaccines and the usual routine.")
                        bullet("arrow.uturn.backward.circle.fill", "Every walk, pee and poop they log comes straight back to you.")
                        bullet("eye.slash.fill", "They only see \(dog.name). Not your other dogs, not your history beyond the last 60 days.")
                        bullet("timer", "When the time's up, \(dog.name) leaves their phone on their own, after one last update to you.")
                        bullet("lock.fill", "Locked on your phone before it's sent. Our server can't read it.")
                    }
                    .padding(.top, 6)
                }
                .font(.subheadline)
                DatePicker("Back home", selection: $until, in: Date.now.addingTimeInterval(3600)..., displayedComponents: [.date, .hourAndMinute])
                Button {
                    working = true
                    Task {
                        handing = await passes.lend(dog, until: until)
                        working = false
                    }
                } label: {
                    Label(working ? "Making the pass…" : "Make a sitter pass", systemImage: "ticket.fill")
                }
                .buttonStyle(TintedButtonStyle())
                .disabled(working)
            }
            if let problem = passes.problem {
                Text(problem).font(.footnote).foregroundStyle(Color.lokiCoral)
            }
        }
        .padding(16)
        .glassCard()
        .sheet(item: $handing) { pass in
            NavigationStack { PassHandoverView(pass: pass) }
        }
    }

    @ViewBuilder
    private func active(_ pass: PassSync.Pass) -> some View {
        Label("With your sitter until \(pass.endsAt.formatted(date: .abbreviated, time: .shortened))", systemImage: "checkmark.seal.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.lokiMint)
        Text("Their walks and bathroom breaks show up in your log as they happen.")
            .font(.caption).foregroundStyle(.secondary)
        Button { handing = pass } label: {
            Label("Show the pass again", systemImage: "qrcode")
        }
        DatePicker("Back home", selection: $newEnd, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
            .onAppear { newEnd = pass.endsAt }
        if abs(newEnd.timeIntervalSince(pass.endsAt)) > 59 {
            Button {
                Task { await passes.change(pass, endsAt: newEnd) }
            } label: {
                Label("Change to \(newEnd.formatted(date: .abbreviated, time: .shortened))", systemImage: "calendar.badge.clock")
            }
        }
        Button(role: .destructive) {
            Task { await passes.change(pass, endsAt: .now) }
        } label: {
            Label("\(dog.name) is home: end the pass", systemImage: "house.fill")
        }
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Color.lokiMint)
        }
        .font(.caption)
    }
}

/// Hand the pass to the sitter: phone to phone, QR code, or a text or email.
struct PassHandoverView: View {
    let pass: PassSync.Pass

    @Environment(\.dismiss) private var dismiss
    @State private var nearby = NearbyInvite.shared
    @AppStorage("walkerName") private var name = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("Give \(pass.dogName)'s pass to your sitter")
                    .font(.title3.weight(.heavy)).multilineTextAlignment(.center)
                Text("They need LOKI on their iPhone first. Any one of these works.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)

                if let url = PassSync.shared.link(pass) {
                    step("1", "Next to each other") {
                        if nearby.mode == .sharing {
                            Label(nearby.status ?? "Waiting…", systemImage: "antenna.radiowaves.left.and.right")
                                .font(.subheadline)
                            Button("Stop", role: .cancel) { nearby.stop() }
                        } else {
                            Button {
                                nearby.startSharing(url, name: name)
                            } label: {
                                Label("Share with a phone nearby", systemImage: "iphone.radiowaves.left.and.right")
                            }
                            .buttonStyle(TintedButtonStyle())
                            Text("On their iPhone: LOKI, Settings, Household, Join a phone nearby. You tap Allow.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    step("2", "Or scan") {
                        if let code = QRCode.image(for: url.absoluteString) {
                            Image(uiImage: code)
                                .interpolation(.none).resizable().scaledToFit()
                                .frame(width: 190, height: 190)
                                .padding(12)
                                .background(.white, in: RoundedRectangle(cornerRadius: 18))
                                .accessibilityLabel("Sitter pass QR code")
                        }
                        Text("They point their iPhone Camera here and tap Open in LOKI.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    step("3", "Or send it") {
                        ShareLink(item: url,
                                  subject: Text("\(pass.dogName)'s sitter pass"),
                                  message: Text("Here's \(pass.dogName)'s sitter pass for LOKI. Open it on your iPhone with LOKI installed:")) {
                            Label("Text or email the pass", systemImage: "paperplane.fill")
                        }
                    }
                }
                Text("Anyone with this pass can see \(pass.dogName)'s care sheet until it ends, so only give it to your sitter.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(20)
        }
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiLilac]))
        .navigationTitle("Sitter pass")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { nearby.stop(); dismiss() } } }
        .alert("Let \(nearby.asking?.displayName ?? "them") have the pass?",
               isPresented: Binding(get: { nearby.asking != nil }, set: { if !$0 && nearby.asking != nil { nearby.respond(allow: false) } })) {
            Button("Allow") { nearby.respond(allow: true) }
            Button("Not now", role: .cancel) { nearby.respond(allow: false) }
        } message: {
            Text("They'll get \(pass.dogName)'s care sheet until the pass ends. Only allow your sitter.")
        }
    }

    private func step<Content: View>(_ number: String, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 10) {
            HStack {
                Text(number).font(.caption.weight(.heavy))
                    .frame(width: 22, height: 22).background(Color.lokiMint.opacity(0.25), in: Circle())
                Text(title).font(.headline)
                Spacer()
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .glassCard()
    }
}

/// On the sitter's iPhone: who's visiting, until when, and a way to send them home early.
struct VisitingBanner: View {
    let dog: Dog
    @State private var confirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Visiting until \(dog.visitingUntil?.formatted(date: .abbreviated, time: .shortened) ?? "")",
                  systemImage: "house.and.flag.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.lokiMint)
            Text("Everything you log for \(dog.name) goes back to their owner. When the stay ends, \(dog.name) leaves this iPhone on their own. Changes to the profile stay on your phone.")
                .font(.caption).foregroundStyle(.secondary)
            Button("Send \(dog.name) home now", role: .destructive) { confirm = true }
                .font(.subheadline)
        }
        .confirmationDialog("Send \(dog.name) home now? Everything you logged goes to their owner first.",
                            isPresented: $confirm, titleVisibility: .visible) {
            Button("Send home", role: .destructive) {
                if let pass = PassSync.shared.visiting(dog.id) { Task { await PassSync.shared.sendHome(pass) } }
            }
        }
    }
}
