import SwiftUI

/// Share tab, Sitter: lend one or more dogs to a sitter who has LOKI. Explains itself in plain words.
struct LendToSitterCard: View {
    let dogs: [Dog]

    @State private var passes = PassSync.shared
    @State private var until = LendToSitterCard.defaultEnd
    @State private var working = false
    @State private var handing: PassGroup?
    @State private var showHow = false

    static var defaultEnd: Date {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: 3, to: .now) ?? .now
        return cal.date(bySettingHour: 18, minute: 0, second: 0, of: day) ?? day
    }

    /// The chosen dogs not already with a sitter.
    private var free: [Dog] { dogs.filter { passes.lent($0.id) == nil } }
    private var names: String { DogNames.label(free.map(\.name)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "house.and.flag.fill").font(.title2).foregroundStyle(Color.lokiMint)
                    .accessibilityHidden(true)
                Text(free.isEmpty ? "With your sitter" : "Lend \(names) to a sitter").font(.headline)
                    .lineLimit(2)
            }
            ForEach(dogs.filter { passes.lent($0.id) != nil }) { dog in
                if let pass = passes.lent(dog.id) {
                    LentPassRow(dog: dog, pass: pass) { handing = PassGroup(passes: passes.together(pass)) }
                }
            }
            if !free.isEmpty {
                Text(free.count == 1 ? "Does your sitter have LOKI? Lend them \(names) for the stay."
                     : "Does your sitter have LOKI? Lend them all \(free.count) for the stay, with one pass.")
                    .font(.subheadline)
                DisclosureGroup("How it works", isExpanded: $showHow) {
                    VStack(alignment: .leading, spacing: 8) {
                        bullet("doc.text.fill", "They get each dog's care sheet in their LOKI: food, meds, vet, vaccines and the usual routine.")
                        bullet("arrow.uturn.backward.circle.fill", "Every walk, pee and poop they log comes straight back to you.")
                        bullet("eye.slash.fill", "They only see the dogs you lend. Not your other dogs, not your history beyond the last 60 days.")
                        bullet("timer", "When the time's up, the dogs leave their phone on their own, after one last update to you.")
                        bullet("lock.fill", "Locked on your phone before it's sent. Our server can't read it.")
                    }
                    .padding(.top, 6)
                }
                .font(.subheadline)
                DatePicker("Back home", selection: $until, in: Date.now.addingTimeInterval(3600)..., displayedComponents: [.date, .hourAndMinute])
                Button {
                    working = true
                    Task {
                        let made = await passes.lend(free, until: until)
                        if !made.isEmpty { handing = PassGroup(passes: made) }
                        working = false
                    }
                } label: {
                    Label(working ? "Making the pass…" : (free.count == 1 ? "Make a sitter pass" : "Make one pass for \(free.count) dogs"),
                          systemImage: "ticket.fill")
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
        .sheet(item: $handing) { group in
            NavigationStack { PassHandoverView(passes: group.passes) }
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

/// Passes handed over together.
struct PassGroup: Identifiable {
    let passes: [PassSync.Pass]
    var id: UUID { passes.first?.id ?? UUID() }
}

/// One dog that's with the sitter: until when, show the pass again, change the time, or bring them home.
struct LentPassRow: View {
    let dog: Dog
    let pass: PassSync.Pass
    var showAgain: () -> Void

    @State private var newEnd = Date.now
    private var passes: PassSync { PassSync.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("\(dog.name) is with your sitter until \(pass.endsAt.formatted(date: .abbreviated, time: .shortened))",
                  systemImage: "checkmark.seal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.lokiMint)
            Text("Their walks and bathroom breaks show up in your log as they happen.")
                .font(.caption).foregroundStyle(.secondary)
            Button(action: showAgain) {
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
        .padding(12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Hand the pass to the sitter: phone to phone, QR code, or a text or email.
struct PassHandoverView: View {
    let passes: [PassSync.Pass]
    private var names: String { DogNames.label(passes.map(\.dogName)) }
    private var plural: Bool { passes.count > 1 }

    @Environment(\.dismiss) private var dismiss
    @State private var nearby = NearbyInvite.shared
    @AppStorage("walkerName") private var name = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text(plural ? "Give the pass for \(names) to your sitter" : "Give \(names)'s pass to your sitter")
                    .font(.title3.weight(.heavy)).multilineTextAlignment(.center)
                Text("They need LOKI on their iPhone first. Any one of these works.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)

                if let url = PassSync.shared.link(passes) {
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
                                  subject: Text("Sitter pass for \(names)"),
                                  message: Text("Here's the sitter pass for \(names) on LOKI. Open it on your iPhone with LOKI installed:")) {
                            Label("Text or email the pass", systemImage: "paperplane.fill")
                        }
                    }
                }
                Text("Anyone with this pass can see \(plural ? "these dogs' care sheets" : "\(names)'s care sheet") until it ends, so only give it to your sitter.")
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
            Text("They'll get \(plural ? "the care sheets for \(names)" : "\(names)'s care sheet") until the pass ends. Only allow your sitter.")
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
    @State private var showingCard = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Visiting until \(dog.visitingUntil?.formatted(date: .abbreviated, time: .shortened) ?? "")",
                  systemImage: "house.and.flag.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.lokiMint)
            Text("Everything you log for \(dog.name) goes back to their owner. When the stay ends, \(dog.name) leaves this iPhone on their own. Changes to the profile stay on your phone.")
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Button { showingCard = true } label: { Label("Quick card", systemImage: "list.bullet.rectangle.portrait") }
                Button("Send \(dog.name) home now", role: .destructive) { confirm = true }
            }
            .font(.subheadline)
        }
        .sheet(isPresented: $showingCard) { SitterQuickCard(dog: dog) }
        .confirmationDialog("Send \(dog.name) home now? Everything you logged goes to their owner first.",
                            isPresented: $confirm, titleVisibility: .visible) {
            Button("Send home", role: .destructive) {
                if let pass = PassSync.shared.visiting(dog.id) { Task { await PassSync.shared.sendHome(pass) } }
            }
        }
    }
}

/// The short version of the care sheet, for a sitter. Pops up the first time a visiting dog
/// is opened, and any time from the banner on the dog's page. Only what matters right now:
/// allergies and meds first, then food, then who to call.
struct SitterQuickCard: View {
    let dog: Dog
    @Environment(\.dismiss) private var dismiss

    /// Shown once per stay.
    static func seenKey(_ dog: Dog) -> String {
        "sitterCard.\(dog.id.uuidString).\(Int(dog.visitingUntil?.timeIntervalSince1970 ?? 0))"
    }

    private func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    DogPortrait(dog: dog, width: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Meet \(dog.name)").font(.title.weight(.heavy))
                        if !dog.visitingFrom.isEmpty {
                            Text("From \(dog.visitingFrom)").font(.subheadline).foregroundStyle(.secondary)
                        }
                        if let until = dog.visitingUntil {
                            Label("Staying until \(until.formatted(.dateTime.weekday(.wide).hour().minute()))", systemImage: "house.and.flag.fill")
                                .font(.caption.weight(.bold)).foregroundStyle(Color.lokiMint)
                        }
                    }
                }

                let mustKnow = [("Allergies", dog.allergies, "allergens"), ("Medications", dog.medications, "pills.fill"),
                                ("Conditions", dog.conditions, "heart.text.square.fill")].filter { !clean($0.1).isEmpty }
                if !mustKnow.isEmpty {
                    section("Must know", "exclamationmark.triangle.fill", tint: .lokiCoral) {
                        ForEach(Array(mustKnow.enumerated()), id: \.offset) { _, item in
                            row(item.0, clean(item.1), item.2, tint: .lokiCoral)
                        }
                    }
                }

                if !dog.feedingSummary.isEmpty {
                    section("Food", "fork.knife", tint: .lokiPeach) {
                        Text(dog.feedingSummary).font(.body)
                    }
                }

                let walks = dog.goalMinutes > 0 ? "About \(dog.goalMinutes) active minutes a day." : ""
                if !walks.isEmpty {
                    section("Day to day", "figure.walk", tint: .lokiMint) {
                        Text(walks)
                    }
                }

                let behavior = dog.behaviorProfile.lines + (clean(dog.behavior).isEmpty ? [] : [clean(dog.behavior)])
                if !behavior.isEmpty {
                    section("Behavior", "brain.head.profile", tint: .lokiLilac) {
                        ForEach(Array(behavior.enumerated()), id: \.offset) { _, line in
                            Text(line).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                let calls = [("Owner's vet", dog.vetName, dog.vetPhone), ("Emergency vet", dog.emergencyVetName, dog.emergencyVetPhone),
                             ("Backup person", dog.backupName, dog.backupPhone)].filter { !clean($0.2).isEmpty }
                if !calls.isEmpty {
                    section("Who to call", "phone.fill", tint: .lokiSky) {
                        ForEach(Array(calls.enumerated()), id: \.offset) { _, call in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(call.0).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                    Text(clean(call.1).isEmpty ? call.2 : clean(call.1)).font(.subheadline.weight(.semibold))
                                }
                                Spacer()
                                if let url = URL(string: "tel:\(call.2.filter { $0.isNumber || $0 == "+" })") {
                                    Link(destination: url) { Image(systemName: "phone.fill").frame(width: 40, height: 40) }
                                        .buttonStyle(.plain)
                                        .glassOrb(tint: .lokiSky)
                                        .accessibilityLabel("Call \(call.0)")
                                }
                            }
                        }
                    }
                }

                Text("Everything you log for \(dog.name) goes back to their owner. Find this card again on \(dog.name)'s page.")
                    .font(.caption).foregroundStyle(.secondary)

                Button { dismiss() } label: { Label("Got it", systemImage: "checkmark") }
                    .buttonStyle(TintedButtonStyle())
            }
            .padding(20)
        }
        .background(GlowBackground(colors: [.lokiMint, .lokiPeach, .lokiSky]))
    }

    private func section<Content: View>(_ title: String, _ symbol: String, tint: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol).font(.headline).foregroundStyle(tint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(radius: 22)
    }

    private func row(_ title: String, _ value: String, _ symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(tint)
            Text(value).font(.body.weight(.semibold))
        }
    }
}
