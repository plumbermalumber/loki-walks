import SwiftUI
import SwiftData
import Charts
import PhotosUI

struct DogsView: View {
    @AppStorage(Units.key) private var metric = false
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Query private var activities: [Activity]
    @Query private var vaccines: [Vaccine]
    @State private var showingAdd = false
    @State private var showingSettings = false
    @AppStorage(TuckedButtons.key) private var tucked = false
    @AppStorage(TuckedButtons.leftKey) private var tuckLeft = true
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    var body: some View {
        NavigationStack {
            ZStack {
                GlowBackground(colors: [.lokiGold, .lokiPeach, .lokiMint])
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(dogs) { dog in
                            NavigationLink { DogEditView(dog: dog) } label: { row(dog) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Dogs")
            .toolbar {
                if !(tucked && tuckLeft) || voiceOver {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { showingSettings = true } label: { Image(systemName: "gearshape") }
                            .accessibilityLabel("Settings")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if tucked && tuckLeft && !voiceOver {
                        // Plus springs out the gear; tap plus again to add a dog.
                        FanMenu(items: [FanItem(id: "settings", symbol: "gearshape", label: "Settings") { showingSettings = true }],
                                triggerLabel: "Add a dog", openAction: { showingAdd = true }) {
                            Image(systemName: "plus")
                        }
                    } else {
                        Button { showingAdd = true } label: { Image(systemName: "plus") }
                            .accessibilityLabel("Add a dog")
                    }
                }
            }
            .navigationDestination(isPresented: $showingSettings) { SettingsView() }
            .sheet(isPresented: $showingAdd) { NavigationStack { DogEditView(dog: nil) } }
        }
    }

    /// Today's minutes, the streak, and the single most useful heads-up for the card.
    private func cardFacts(_ dog: Dog) -> (today: Int, streak: Int, note: CardNote?) {
        let records = activities.filter { $0.dogIDs.contains(dog.id) }.map(\.record)
        let today = RewardEngine.minutes(on: .now, in: records)
        let streak = RewardEngine.currentStreak(in: records, goal: dog.goalMinutes)
        let shots = vaccines.filter { $0.dogID == dog.id }
        if let overdue = shots.first(where: { $0.isOverdue }) {
            return (today, streak, CardNote(text: "\(overdue.name) is overdue", symbol: "syringe.fill", urgent: true))
        }
        if let soon = shots.compactMap({ s in s.due.map { (s.name, $0) } }).filter({ $0.1 > .now }).min(by: { $0.1 < $1.1 }),
           soon.1.timeIntervalSinceNow < 30 * 86_400 {
            return (today, streak, CardNote(text: "\(soon.0) due \(soon.1.formatted(.relative(presentation: .named)))", symbol: "syringe", urgent: false))
        }
        if let birthday = dog.birthday,
           let next = Calendar.current.nextDate(after: Calendar.current.startOfDay(for: .now),
                                                matching: Calendar.current.dateComponents([.month, .day], from: birthday),
                                                matchingPolicy: .nextTime),
           next.timeIntervalSinceNow < 14 * 86_400 {
            return (today, streak, CardNote(text: "Birthday \(next.formatted(.relative(presentation: .named)))", symbol: "birthday.cake.fill", urgent: false))
        }
        return (today, streak, nil)
    }

    private func lastBreak(_ date: Date?, poop: Bool) -> some View {
        HStack(spacing: 4) {
            if poop {
                PoopShape().fill(Color.lokiLilac).frame(width: 14, height: 12)
            } else {
                Image(systemName: "drop.fill").foregroundStyle(Color.lokiLilac)
            }
            // Always one line at the same size. When the long form doesn't fit, a shorter one is used.
            let kind = poop ? "poop" : "pee"
            ViewThatFits(in: .horizontal) {
                Text("Last \(kind) \(date.map { Format.ago($0).lowercased() } ?? "not logged yet")")
                Text("\(kind.capitalized) \(date.map { Format.agoShort($0).lowercased() } ?? "not yet")")
            }
            .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last \(poop ? "poop" : "pee"): \(date.map { Format.ago($0) } ?? "none yet")")
    }

    private func ageAndWeight(_ dog: Dog) -> String {
        var parts: [String] = []
        if let months = Goals.ageInMonths(birthday: dog.birthday) {
            switch months {
            case ..<1: parts.append("Brand new")
            case 1: parts.append("1 month")
            case ..<12: parts.append("\(months) months")
            case 12..<24: parts.append("1 year")
            default: parts.append("\(months / 12) years")
            }
        }
        if dog.weightLb > 0 { parts.append(Format.weight(dog.weightLb, metric: metric)) }
        return parts.isEmpty ? "Add a birthday and weight" : parts.joined(separator: " · ")
    }

    private func row(_ dog: Dog) -> some View {
        HStack(spacing: 16) {
            DogPortrait(dog: dog, width: 104)
                .shadow(color: Color.lokiGold.opacity(0.35), radius: 12)
            let facts = cardFacts(dog)
            VStack(alignment: .leading, spacing: 6) {
                Text(dog.name).font(.title.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.7)
                if !dog.breed.isEmpty {
                    Text(dog.breed).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
                if let until = dog.visitingUntil {
                    Label("Visiting until \(until.formatted(.dateTime.weekday(.abbreviated).hour().minute()))", systemImage: "house.and.flag.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.lokiMint)
                } else if let pass = PassSync.shared.lent(dog.id) {
                    Label("With sitter until \(pass.endsAt.formatted(.dateTime.weekday(.abbreviated).hour().minute()))", systemImage: "ticket.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.lokiMint)
                }
                // Age and weight at a glance.
                Label(ageAndWeight(dog), systemImage: "pawprint.fill")
                    .font(.subheadline.weight(.semibold))
                if facts.streak > 0 {
                    Label("\(StreakText.headline(facts.streak).big) streak", systemImage: "flame.fill")
                        .font(.subheadline).foregroundStyle(Color.lokiPeach)
                }
                // Last pee and poop: things only the owner logs, so a commute can't sneak in.
                TimelineView(.periodic(from: .now, by: 60)) { _ in
                    let breaks = activities.filter { $0.dogIDs.contains(dog.id) && $0.kind == .bathroom }
                    VStack(alignment: .leading, spacing: 6) {
                        lastBreak(breaks.filter { $0.bathroomRaw == BathroomType.pee.rawValue }.map(\.end).max(), poop: false)
                        lastBreak(breaks.filter { $0.bathroomRaw == BathroomType.poop.rawValue }.map(\.end).max(), poop: true)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                if let note = facts.note {
                    Label(note.text, systemImage: note.symbol)
                        .font(.subheadline).foregroundStyle(note.urgent ? Color.lokiCoral : Color.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.headline).foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(16)
        .glassCard(radius: 32)
        .accessibilityElement(children: .combine)
    }
}

/// The dog's photo as a tall rounded rectangle, for the Dogs tab cards.
struct DogPortrait: View {
    let dog: Dog
    var width: CGFloat = 104

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        ZStack {
            if let data = dog.photo, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [Color.lokiGold.opacity(0.35), Color.lokiPeach.opacity(0.2)], startPoint: .top, endPoint: .bottom)
                Text(String(dog.name.prefix(1)).uppercased())
                    .font(.system(size: width * 0.42, weight: .heavy))
            }
        }
        .frame(width: width, height: width * 4 / 3)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.lokiGold.opacity(0.6), lineWidth: 2))
        .accessibilityLabel("\(dog.name)'s photo")
    }
}

/// The dog's photo in a circle, or their first initial if there's no photo yet.
struct DogAvatar: View {
    let dog: Dog?
    var size: CGFloat = 40
    var photoData: Data? = nil

    var body: some View {
        let data = photoData ?? dog?.photo
        ZStack {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.lokiGold.opacity(0.22)
                Text(String((dog?.name ?? "?").prefix(1)).uppercased())
                    .font(.system(size: size * 0.42, weight: .heavy))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.lokiGold.opacity(0.6), lineWidth: max(1.5, size / 30)))
        .accessibilityLabel(dog.map { "\($0.name)'s photo" } ?? "Dog photo")
    }
}

struct DogEditView: View {
    let dog: Dog?
    /// Shown as a sheet (from Today): adds a back button in the top left.
    var showsClose = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    // About
    @State private var name = ""
    @State private var breed = ""
    @State private var size: DogSize = .medium
    @State private var weight = 40.0
    @State private var color = ""
    @State private var hasBirthday = false
    @State private var birthday = Calendar.current.date(byAdding: .year, value: -3, to: .now) ?? .now
    @State private var goal = 60.0
    // Photo
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var photoChanged = false
    @State private var cropTarget: CropTarget?
    @State private var weightRange: WeightRange = .all
    @State private var created: Dog?
    @State private var removed = false
    // Health profile
    @State private var sex = ""
    @State private var neutered = false
    @State private var microchip = ""
    @State private var conditions = ""
    @State private var allergies = ""
    @State private var medications = ""
    @State private var behavior = ""
    @State private var diet = ""
    @State private var vetName = ""
    @State private var vetPhone = ""
    @State private var emergencyVetName = ""
    @State private var emergencyVetPhone = ""
    @State private var backupName = ""
    @State private var backupPhone = ""
    // Per-activity targets
    @State private var walkGoal = 0.0
    @State private var jogGoal = 0.0
    @State private var playGoal = 0.0
    @State private var peeGoal = 0
    @State private var poopGoal = 0
    @State private var showTargets = false
    @State private var showingAI = false
    @State private var vaccinesToAdd: [DogDraft.VaccineDraft] = []
    @State private var addRecord = false
    /// Paper items for a dog that isn't saved yet; added when Add is tapped.
    @State private var pendingPaper: ([DogDraft.VaccineDraft], DogDraft?, Data?)?
    @AppStorage(LocalAI.enabledKey) private var aiEnabled = false

    // Page layout
    @AppStorage("profile.open") private var openRaw = "about"
    @AppStorage(TuckedButtons.key) private var tucked = false
    @AppStorage(DogArt.animateKey) private var animatePhoto = true
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var atTop = true
    @State private var photoFlash = false
    @State private var showingSettings = false
    @State private var showingHistory = false
    @Query(sort: \VetRecord.date, order: .reverse) private var allRecords: [VetRecord]

    @State private var loaded = false
    @State private var confirmDelete = false
    @State private var addingVaccine = false
    @AppStorage(Units.key) private var metric = false
    @Query(sort: \WeightEntry.date) private var allWeights: [WeightEntry]
    @Query(sort: \Vaccine.given, order: .reverse) private var allVaccines: [Vaccine]

    private var advice: GoalAdvice { Goals.suggestion(size: size, birthday: hasBirthday ? birthday : nil) }

    var body: some View {
        ScrollViewReader { proxy in
            Form {
                photoHeader

                if let dog, dog.isVisiting {
                    Section { VisitingBanner(dog: dog) }
                }

                if aiEnabled && LocalAI.isAvailable {
                    Section {
                        Button { showingAI = true } label: {
                            HStack {
                                Label("Fill in with AI", systemImage: "sparkles")
                                Spacer()
                                AIBadge()
                            }
                        }
                    } footer: {
                        Text("Scan a vet paper, pick a photo, or type notes. Read on this iPhone. You check everything first.")
                    }
                }

                if let dog {
                    Section {
                        NavigationLink { DogHistoryView(dog: dog) } label: { HistoryPreview(dog: dog) }
                    }
                }

                if dog != nil {
                    Section {
                        HStack {
                            Spacer()
                            Button(allOpen ? "Fold all" : "Unfold all") { setAll(open: !allOpen) }
                                .font(.caption.weight(.bold))
                                .buttonStyle(.borderless)
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                }

                Section {
                    foldHeader("about", "About", "pawprint.fill", tint: .lokiGold, summary: aboutSummary)
                    if isOpen("about") {
                        TextField("Name", text: $name)
                        TextField("Breed (optional)", text: $breed)
                        Picker("Size", selection: $size) {
                            ForEach(DogSize.allCases) { s in Text("\(s.title) (\(s.weightHint))").tag(s) }
                        }
                        TextField("Color (optional)", text: $color)
                        Picker("Sex", selection: $sex) {
                            Text("Not set").tag("")
                            Text("Male").tag("Male")
                            Text("Female").tag("Female")
                        }
                        Toggle("Spayed or neutered", isOn: $neutered)
                        Toggle("Birthday", isOn: $hasBirthday.animation())
                        if hasBirthday {
                            DatePicker("Born", selection: $birthday, in: ...Date.now, displayedComponents: .date)
                        }
                    }
                } footer: {
                    if isOpen("about") {
                        Text("On their birthday LOKI says happy birthday, and any walk earns the Birthday Zoomies badge. An adoption day works too.")
                    }
                }

                weightSection(dog)

                goalSection

                Section {
                    foldHeader("health", "Health", "heart.text.square.fill", tint: .lokiCoral, summary: healthSummary)
                    if isOpen("health") {
                        TextField("Microchip number", text: $microchip)
                            .keyboardType(.numbersAndPunctuation)
                        longField("Conditions or illnesses", text: $conditions, hint: "Hip dysplasia, diabetes...")
                        longField("Allergies", text: $allergies, hint: "Chicken, pollen...")
                        longField("Medications", text: $medications, hint: "Name, dose, how often")
                        longField("Behavior", text: $behavior, hint: "Nervous with strangers, hates nail trims...")
                        longField("Diet", text: $diet, hint: "Food, amount, treats")
                    }
                } footer: {
                    if isOpen("health") { Text("All optional. Goes on the vet report and the sitter's care sheet.") }
                }

                Section {
                    foldHeader("contacts", "Contacts", "phone.fill", tint: .lokiMint, summary: contactsSummary)
                    if isOpen("contacts") {
                        if let dog, hasAnyPhone {
                            NavigationLink { ContactsView(dog: dog) } label: {
                                Label("Call or text", systemImage: "phone.arrow.up.right.fill").foregroundStyle(Color.lokiMint)
                            }
                        }
                        contactRow("Vet", name: $vetName, phone: $vetPhone, hint: "Clinic or vet")
                        contactRow("Emergency vet", name: $emergencyVetName, phone: $emergencyVetPhone, hint: "24-hour clinic")
                        contactRow("Backup person", name: $backupName, phone: $backupPhone, hint: "Neighbor, family")
                    }
                } footer: {
                    if isOpen("contacts") { Text("Handy for sitters: it's all on the care sheet too.") }
                }

                if let dog { vaccineSection(dog) }

                if let dog {
                    Section {
                        foldHeader("records", "Vet records", "doc.text.fill", tint: .lokiSky, summary: recordsSummary(dog))
                        if isOpen("records") { VetRecordRows(dog: dog) }
                    } footer: {
                        if isOpen("records") { Text("Visit notes and photos of vet papers. Kept on this iPhone and in your own iCloud.") }
                    }
                }

                if dog != nil {
                    Section {
                        Button("Remove dog", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !atTop {
                    Button {
                        withAnimation(.snappy) { proxy.scrollTo("top", anchor: .top) }
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.headline.weight(.bold))
                            .frame(width: 50, height: 50)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .glassOrb(tint: .lokiGold)
                    .padding(.trailing, 20)
                    .padding(.bottom, 12)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
                    .accessibilityLabel("Back to top")
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: atTop)
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiGold, .lokiMint, .lokiSky]))
        .navigationTitle(dog == nil ? "New dog" : name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if dog == nil {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            } else if showsClose {
                // The back button stays top left, same as everywhere else.
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "chevron.left").fontWeight(.semibold) }
                        .accessibilityLabel("Back")
                }
            }
            if let dog {
                ToolbarItem(placement: .topBarTrailing) {
                    if tucked && !voiceOver {
                        // The photo springs out the other buttons, same as on Today.
                        FanMenu(items: fanItems(dog), triggerLabel: "More for \(name)") {
                            DogAvatar(dog: dog, size: 30, photoData: photoData)
                        }
                    } else {
                        // Settings lives here too, so it's always one tap away.
                        Button { showingSettings = true } label: { Image(systemName: "gearshape") }
                            .accessibilityLabel("Settings")
                    }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(dog == nil ? "Add" : "Done") { save() }
                    .fontWeight(.bold)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            // A Done button above the keyboard that saves as it closes the keyboard.
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    if dog != nil { persist() }
                }
                .fontWeight(.bold)
            }
        }
        // Existing dogs save themselves when you leave the page. No Save button to forget.
        .onDisappear { if dog != nil && !removed { persist() } }
        .confirmationDialog("Remove \(name)? Their activity history stays on this iPhone.", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                removed = true
                if let dog { context.delete(dog); DataController.shared.save() }
                dismiss()
            }
        }
        .sheet(isPresented: $showingAI) {
            NavigationStack { AIFillView(current: draft, dogName: name, onUse: apply) }
        }
        .navigationDestination(isPresented: $showingSettings) { SettingsView() }
        .navigationDestination(isPresented: $showingHistory) {
            if let dog { DogHistoryView(dog: dog) }
        }
        .sheet(isPresented: $addingVaccine) {
            if let dog { NavigationStack { VaccineEditView(dog: dog) } }
        }
        .onAppear(perform: load)
        .onChange(of: size) { _, _ in if dog == nil { goal = Double(advice.range.lowerBound) } }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            // Load the photo, then let the person crop it before it's used.
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let small = Self.shrink(data, maxSide: 2000), let image = UIImage(data: small) {
                    await MainActor.run { cropTarget = CropTarget(image: image) }
                }
            }
        }
        .fullScreenCover(item: $cropTarget) { target in
            PhotoCropView(image: target.image) { cropped in
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                    photoData = Self.shrink(cropped) ?? cropped
                    photoChanged = true
                }
                photoItem = nil
            }
        }
    }

    // MARK: Sections

    static let draftID = UUID()

    private var photoHeader: some View {
        Section {
            VStack(spacing: 10) {
                DogPhotoStage(id: dog?.id ?? Self.draftID, photo: photoData, size: 150,
                              fallback: AnyView(DogAvatar(dog: dog, size: 120, photoData: photoData)
                                .shadow(color: Color.lokiGold.opacity(0.4), radius: 16)))
                    // A camera-shutter blink when switching between the moving and the still photo.
                    .scaleEffect(photoFlash ? 0.9 : 1)
                    .overlay {
                        RadialGradient(colors: [.white.opacity(0.95), .white.opacity(0)], center: .center, startRadius: 0, endRadius: 110)
                            .blendMode(.plusLighter)
                            .opacity(photoFlash ? 1 : 0)
                            .allowsHitTesting(false)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if photoData != nil && !reduceMotion { liveToggle.offset(x: 22, y: 2) }
                    }
                    .frame(maxWidth: .infinity)
                    // Tap the photo to crop it again.
                    .onTapGesture {
                        if let data = photoData, let image = UIImage(data: data) { cropTarget = CropTarget(image: image) }
                    }
                    .accessibilityAction(named: "Crop photo") {
                        if let data = photoData, let image = UIImage(data: data) { cropTarget = CropTarget(image: image) }
                    }
                HStack(spacing: 16) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(photoData == nil ? "Add photo" : "Change photo", systemImage: "camera.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    if photoData != nil {
                        Button(role: .destructive) {
                            withAnimation { photoData = nil; photoChanged = true; photoItem = nil }
                        } label: {
                            Label("Remove", systemImage: "trash").font(.subheadline.weight(.semibold))
                        }
                    }
                }
                .buttonStyle(.borderless)
            }
            .padding(.vertical, 6)
            .id("top")
            .onAppear { atTop = true }
            .onDisappear { atTop = false }
        }
        .listRowBackground(Color.clear)
    }

    /// A small LIVE or STILL switch by the photo. The photo blinks like a camera shutter as it changes.
    private var liveToggle: some View {
        Button {
            withAnimation(.easeOut(duration: 0.12)) { photoFlash = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) {
                    animatePhoto.toggle()
                    photoFlash = false
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: animatePhoto ? "livephoto" : "livephoto.slash")
                    .contentTransition(.symbolEffect(.replace))
                Text(animatePhoto ? "LIVE" : "STILL")
                    .font(.caption2.weight(.heavy))
                    .tracking(1.2)
                    .contentTransition(.interpolate)
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(animatePhoto ? Color.lokiGold : Color.secondary)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder((animatePhoto ? Color.lokiGold : Color.secondary).opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.6), trigger: animatePhoto)
        .accessibilityLabel("Moving photo")
        .accessibilityValue(animatePhoto ? "On" : "Off")
        .accessibilityHint("Switches between the moving and the still photo")
    }

    // MARK: Folding sections

    private static let foldIDs = ["about", "weight", "goals", "health", "contacts", "vaccines", "records"]

    private var openSections: Set<String> { Set(openRaw.split(separator: ",").map(String.init)) }

    /// A new dog shows everything. Existing dogs remember which sections were left open.
    private func isOpen(_ id: String) -> Bool { dog == nil || openSections.contains(id) }

    private var allOpen: Bool { Self.foldIDs.allSatisfy(openSections.contains) }

    private func toggle(_ id: String) {
        var set = openSections
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
        withAnimation(.snappy) { openRaw = set.sorted().joined(separator: ",") }
    }

    private func setAll(open: Bool) {
        withAnimation(.snappy) { openRaw = open ? Self.foldIDs.joined(separator: ",") : "" }
    }

    /// The title row of a folding section: tap anywhere on it. Closed, it shows a one-line summary.
    @ViewBuilder
    private func foldHeader(_ id: String, _ title: String, _ symbol: String, tint: Color, summary: String) -> some View {
        if dog == nil {
            Label(title, systemImage: symbol).font(.headline).foregroundStyle(tint)
        } else {
            let open = isOpen(id)
            Button { toggle(id) } label: {
                HStack(spacing: 12) {
                    Image(systemName: symbol)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 32, height: 32)
                        .background(tint.opacity(0.16), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.headline).foregroundStyle(.primary)
                        if !open && !summary.isEmpty {
                            Text(summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(open ? 0 : -90))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: open)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(open ? "Open" : (summary.isEmpty ? "Folded" : "Folded. \(summary)"))
            .accessibilityHint(open ? "Folds this section" : "Unfolds this section")
            .accessibilityAddTraits(.isButton)
        }
    }

    private var aboutSummary: String {
        var parts = [breed, sex].filter { !$0.isEmpty }
        if let months = hasBirthday ? Goals.ageInMonths(birthday: birthday) : nil {
            parts.append(months < 12 ? "\(months) mo" : "\(months / 12) yr")
        }
        if parts.isEmpty { parts.append(size.title) }
        return parts.joined(separator: " · ")
    }

    private var healthSummary: String {
        let filled = [conditions, allergies, medications, behavior, diet, microchip].filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        if !allergies.isEmpty { return "Allergies: \(allergies)" }
        if !medications.isEmpty { return "Meds: \(medications)" }
        return filled == 0 ? "Nothing added yet" : "\(filled) note\(filled == 1 ? "" : "s")"
    }

    private var hasAnyPhone: Bool {
        [vetPhone, emergencyVetPhone, backupPhone].contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private var contactsSummary: String {
        let names = [vetName, emergencyVetName, backupName].filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return names.isEmpty ? "Add a vet and a backup person" : names.joined(separator: ", ")
    }

    private func recordsSummary(_ dog: Dog) -> String {
        let records = allRecords.filter { $0.dogID == dog.id }
        guard let latest = records.first else { return "Scan or add visit notes" }
        return "\(records.count) record\(records.count == 1 ? "" : "s") · latest \(latest.date.formatted(.dateTime.month(.abbreviated).day().year()))"
    }

    private func fanItems(_ dog: Dog) -> [FanItem] {
        var items = [FanItem(id: "history", symbol: "chart.bar.fill", label: "History") { showingHistory = true }]
        if aiEnabled && LocalAI.isAvailable {
            items.append(FanItem(id: "ai", symbol: "sparkles", label: "Fill in with AI") { showingAI = true })
        }
        items.append(FanItem(id: "settings", symbol: "gearshape", label: "Settings") { showingSettings = true })
        return items
    }

    private func longField(_ title: String, text: Binding<String>, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            TextField(hint, text: text, axis: .vertical).lineLimit(1...4)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func vaccineSection(_ dog: Dog) -> some View {
        let shots = allVaccines.filter { $0.dogID == dog.id }
        let overdue = shots.filter(\.isOverdue).count
        Section {
            foldHeader("vaccines", "Vaccines", "syringe.fill", tint: .lokiSky,
                       summary: shots.isEmpty ? "None added yet" : (overdue > 0 ? "\(overdue) overdue" : "\(shots.count) on file"))
            if isOpen("vaccines") {
            ForEach(shots) { shot in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(shot.name).font(.subheadline.weight(.semibold))
                        Text("Given \(shot.given.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let due = shot.due {
                        Text(shot.isOverdue ? "Overdue" : "Due \(due.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(shot.isOverdue ? Color.lokiCoral : Color.lokiMint)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            .onDelete { offsets in
                for index in offsets { context.delete(shots[index]) }
                DataController.shared.save()
                Reminders.rescheduleVaccines()
            }
            Button { addingVaccine = true } label: { Label("Add vaccine", systemImage: "plus.circle.fill") }
            }
        } footer: {
            if isOpen("vaccines") { Text("Add a due date and LOKI reminds you a week before. Records go on page 1 of the vet report.") }
        }
    }

    /// The overall daily goal, plus optional targets for each activity and for bathroom trips.
    private var goalSection: some View {
        Section {
            foldHeader("goals", "Daily goals", "target", tint: .lokiMint,
                       summary: "\(Int(goal)) active min a day\(targetCount > 0 ? " · \(targetCount) targets" : "")")
            if isOpen("goals") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Active minutes").font(.headline)
                    Spacer()
                    Text("\(Int(goal)) min").font(.title2.weight(.heavy)).contentTransition(.numericText())
                }
                Slider(value: $goal.animation(.snappy), in: Double(Goals.minimum)...Double(Goals.maximum), step: 5)
                    .accessibilityLabel("Daily goal in minutes")
                Text("Suggested for a \(advice.reason): \(advice.range.lowerBound == advice.range.upperBound ? "\(advice.range.lowerBound)" : "\(advice.range.lowerBound) to \(advice.range.upperBound)") min")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(Goals.reaction(goal: Int(goal), advice: advice))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.lokiMint)
                    .animation(.easeInOut, value: Int(goal))
            }
            .padding(.vertical, 4)
            DisclosureGroup(isExpanded: $showTargets.animation()) {
                targetSlider(.walk, value: $walkGoal)
                targetSlider(.jog, value: $jogGoal)
                targetSlider(.play, value: $playGoal)
                Stepper(value: $peeGoal, in: 0...15) {
                    targetLabel("Pees a day", peeGoal == 0 ? "Off" : "\(peeGoal)", tint: .lokiLilac)
                }
                Stepper(value: $poopGoal, in: 0...8) {
                    targetLabel("Poops a day", poopGoal == 0 ? "Off" : "\(poopGoal)", tint: .lokiLilac)
                }
            } label: {
                HStack {
                    Text("Targets for each activity")
                    Spacer()
                    if !showTargets && targetCount > 0 {
                        Text("\(targetCount) on").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            }
        } footer: {
            if isOpen("goals") { Text("Targets are optional and show as a line on the history chart. \(Disclaimers.exercise)") }
        }
    }

    private var targetCount: Int { [walkGoal, jogGoal, playGoal].filter { $0 > 0 }.count + [peeGoal, poopGoal].filter { $0 > 0 }.count }

    private func targetSlider(_ kind: ActivityKind, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            targetLabel("\(kind.title) minutes", value.wrappedValue == 0 ? "Off" : "\(Int(value.wrappedValue)) min", tint: kind.color)
            Slider(value: value.animation(.snappy), in: 0...180, step: 5)
                .tint(kind.color)
                .accessibilityLabel("\(kind.title) target in minutes, 0 is off")
        }
        .padding(.vertical, 2)
    }

    private func targetLabel(_ title: String, _ value: String, tint: Color) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).fontWeight(.bold).foregroundStyle(value == "Off" ? Color.secondary : tint)
                .contentTransition(.numericText())
        }
    }

    /// A name and a phone number on one row.
    private func contactRow(_ title: String, name: Binding<String>, phone: Binding<String>, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack {
                TextField(hint, text: name)
                Divider()
                TextField("Phone", text: phone)
                    .keyboardType(.phonePad)
                    .frame(maxWidth: 140)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func weightSection(_ dog: Dog?) -> some View {
        let entries = dog.map { d in allWeights.filter { $0.dogID == d.id } } ?? []
        let span = (entries.last?.date ?? .now).timeIntervalSince(entries.first?.date ?? .now) / 86_400
        // Range buttons appear only once there's enough history for them to matter.
        let ranges = WeightRange.allCases.filter { $0 == .all || span > Double($0.days ?? 0) }
        let shown = entries.filter { entry in
            guard let days = weightRange.days, ranges.count > 1 else { return true }
            return entry.date >= (Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast)
        }
        Section {
            foldHeader("weight", "Weight", "scalemass.fill", tint: .lokiPeach,
                       summary: Format.weight(weight, metric: metric) + (entries.count > 1 ? " · \(entries.count) weigh-ins" : ""))
            if isOpen("weight") {
            Stepper(Format.weight(weight, metric: metric), value: $weight, in: 2...250)
            if ranges.count > 1 && shown.count >= 2 {
                GlassSegmented(options: ranges, selection: $weightRange, title: { $0.title }, tint: .lokiGold)
                    .accessibilityLabel("Range")
            }
            if shown.count >= 2 {
                Chart(shown) { entry in
                    LineMark(x: .value("Date", entry.date), y: .value("Weight", metric ? entry.pounds * 0.453592 : entry.pounds))
                        .foregroundStyle(Color.lokiGold)
                        .interpolationMethod(.catmullRom)
                    PointMark(x: .value("Date", entry.date), y: .value("Weight", metric ? entry.pounds * 0.453592 : entry.pounds))
                        .foregroundStyle(Color.lokiGold)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 140)
                .accessibilityLabel("Weight over time")
            }
            if let dog, let last = entries.last {
                NavigationLink {
                    WeightHistoryView(dogID: dog.id)
                } label: {
                    HStack {
                        Text("All weigh-ins (\(entries.count))")
                        Spacer()
                        Text("Last \(last.date.formatted(.dateTime.month(.abbreviated).day()))")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            }
        } footer: {
            if isOpen("weight") { Text("Each change is saved as a weigh-in, so you get a history over time.") }
        }
    }

    // MARK: AI

    /// What's on the page now, for the AI to tidy and to show what a suggestion replaces.
    private var draft: DogDraft {
        var d = DogDraft()
        d.name = name; d.breed = breed; d.color = color; d.sex = sex
        d.microchip = microchip; d.conditions = conditions; d.allergies = allergies
        d.medications = medications; d.behavior = behavior; d.diet = diet
        d.vetName = vetName; d.vetPhone = vetPhone
        d.emergencyVetName = emergencyVetName; d.emergencyVetPhone = emergencyVetPhone
        d.backupName = backupName; d.backupPhone = backupPhone
        return d
    }

    /// Copies only the suggestions the person kept switched on.
    private func apply(_ d: DogDraft, _ keys: Set<String>, _ paperPhoto: Data?) {
        withAnimation {
            for key in keys {
                if let index = DogDraft.vaccineIndex(key) {
                    vaccinesToAdd.append(d.vaccines[index])
                    continue
                }
                switch key {
                case "name": name = d.name
                case "breed": breed = d.breed
                case "color": color = d.color
                case "sex": sex = d.sex
                case "neutered": neutered = d.neutered == "yes"
                case "weight": weight = min(250, max(2, d.weightPounds))
                case "birthday": if let b = d.birthday { hasBirthday = true; birthday = b }
                case "microchip": microchip = d.microchip
                case "conditions": conditions = d.conditions
                case "allergies": allergies = d.allergies
                case "medications": medications = d.medications
                case "behavior": behavior = d.behavior
                case "diet": diet = d.diet
                case "vetName": vetName = d.vetName
                case "vetPhone": vetPhone = d.vetPhone
                case "emergencyVetName": emergencyVetName = d.emergencyVetName
                case "emergencyVetPhone": emergencyVetPhone = d.emergencyVetPhone
                case "backupName": backupName = d.backupName
                case "backupPhone": backupPhone = d.backupPhone
                case "visit": addRecord = true
                default: break
                }
            }
        }
        if dog != nil { persist() }
        // Vaccines and the vet record need a saved dog to belong to.
        guard let target = dog ?? created else {
            pendingPaper = (vaccinesToAdd, addRecord ? d : nil, paperPhoto)
            vaccinesToAdd = []; addRecord = false
            return
        }
        addPaperItems(to: target, vaccines: vaccinesToAdd, record: addRecord ? d : nil, photo: paperPhoto)
        vaccinesToAdd = []; addRecord = false
    }

    /// Saves vaccines and a vet record read from a paper. Vaccines already on file aren't added twice.
    private func addPaperItems(to target: Dog, vaccines: [DogDraft.VaccineDraft], record: DogDraft?, photo: Data?) {
        let existing = allVaccines.filter { $0.dogID == target.id }
        for shot in vaccines {
            let duplicate = existing.contains {
                $0.name.lowercased() == shot.name.lowercased() && Calendar.current.isDate($0.given, inSameDayAs: shot.given)
            }
            if !duplicate { context.insert(Vaccine(dogID: target.id, name: shot.name, given: shot.given, due: shot.due)) }
        }
        if let record {
            context.insert(VetRecord(dogID: target.id, date: record.visitDate ?? .now,
                                     title: record.visitTitle.isEmpty ? "Vet visit" : record.visitTitle,
                                     notes: record.visitSummary, image: photo, readByAI: true))
        }
        DataController.shared.save()
        if !vaccines.isEmpty { Reminders.rescheduleVaccines() }
    }

    // MARK: Load and save

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let dog {
            name = dog.name; breed = dog.breed; size = dog.size; weight = dog.weightLb; color = dog.color
            if let b = dog.birthday { hasBirthday = true; birthday = b }
            goal = Double(dog.goalMinutes)
            photoData = dog.photo
            sex = dog.sex; neutered = dog.neutered; microchip = dog.microchip
            conditions = dog.conditions; allergies = dog.allergies; medications = dog.medications
            behavior = dog.behavior; diet = dog.diet; vetName = dog.vetName; vetPhone = dog.vetPhone
            emergencyVetName = dog.emergencyVetName; emergencyVetPhone = dog.emergencyVetPhone
            backupName = dog.backupName; backupPhone = dog.backupPhone
            walkGoal = Double(dog.walkGoalMinutes); jogGoal = Double(dog.jogGoalMinutes)
            playGoal = Double(dog.playGoalMinutes); peeGoal = dog.peeGoal; poopGoal = dog.poopGoal
        } else {
            goal = Double(advice.range.lowerBound)
        }
    }

    private func save() {
        persist()
        if let pending = pendingPaper, let target = created {
            addPaperItems(to: target, vaccines: pending.0, record: pending.1, photo: pending.2)
            pendingPaper = nil
        }
        dismiss()
    }

    /// Writes everything to the database. Safe to call as often as needed.
    private func persist() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let target = dog ?? created ?? {
            let d = Dog(name: trimmed)
            context.insert(d)
            created = d
            return d
        }()
        target.name = trimmed
        target.breed = breed
        target.size = size
        target.weightLb = weight
        target.color = color
        target.birthday = hasBirthday ? birthday : nil
        target.goalMinutes = Int(goal)
        if photoChanged {
            if photoData != nil && target.photo == nil { target.photoAddedAt = .now }
            target.photo = photoData
        }
        target.sex = sex
        target.neutered = neutered
        target.microchip = microchip
        target.conditions = conditions
        target.allergies = allergies
        target.medications = medications
        target.behavior = behavior
        target.diet = diet
        target.vetName = vetName
        target.vetPhone = vetPhone
        target.emergencyVetName = emergencyVetName
        target.emergencyVetPhone = emergencyVetPhone
        target.backupName = backupName
        target.backupPhone = backupPhone
        target.walkGoalMinutes = Int(walkGoal)
        target.jogGoalMinutes = Int(jogGoal)
        target.playGoalMinutes = Int(playGoal)
        target.peeGoal = peeGoal
        target.poopGoal = poopGoal
        if target.hasHealthProfile && target.profileFilledAt == nil { target.profileFilledAt = .now }
        DataController.shared.logWeight(weight, for: target)
        DataController.shared.save()
        UserDefaults.standard.set(target.id.uuidString, forKey: Selection.key)
        Task { await Reminders.askOnce() }
    }

    /// Shrinks a photo to at most 800 pixels wide, so it syncs quickly.
    static func shrink(_ data: Data, maxSide: CGFloat = 800) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }
}

struct VaccineEditView: View {
    let dog: Dog

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var given = Date.now
    @State private var hasDue = true
    @State private var due = Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .now
    @State private var note = ""

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    VaccinePickerView(selection: $name)
                } label: {
                    HStack {
                        Text("Vaccine")
                        Spacer()
                        Text(name.isEmpty ? "Choose" : name).foregroundStyle(.secondary)
                    }
                }
                DatePicker("Given", selection: $given, in: ...Date.now, displayedComponents: .date)
                Toggle("Next one due", isOn: $hasDue.animation())
                if hasDue {
                    DatePicker("Due", selection: $due, displayedComponents: .date)
                }
                TextField("Note (optional)", text: $note, axis: .vertical).lineLimit(1...3)
            } footer: {
                Text("LOKI reminds you a week before the due date.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiLilac]))
        .navigationTitle("Add vaccine")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func save() {
        context.insert(Vaccine(dogID: dog.id, name: name.trimmingCharacters(in: .whitespaces), given: given,
                               due: hasDue ? due : nil, note: note))
        DataController.shared.save()
        Task {
            if hasDue { _ = await Reminders.requestPermission() }
            await MainActor.run { Reminders.rescheduleVaccines() }
        }
        dismiss()
    }
}

/// Common dog vaccines, based on the AAHA Canine Vaccination Guidelines (2022, updated 2024).
/// Search as you type; anything not listed can be added as typed.
enum VaccineCatalog {
    /// Recommended for all dogs.
    static let core = [
        "DHPP (distemper, adenovirus, parvovirus, parainfluenza)",
        "Distemper",
        "Leptospirosis",
        "Parvovirus",
        "Rabies"
    ]
    /// Recommended based on where a dog lives and what they do.
    static let lifestyle = [
        "Bordetella (kennel cough)",
        "Canine influenza",
        "Lyme disease",
        "Rattlesnake"
    ]
}

struct VaccinePickerView: View {
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private func matches(_ list: [String]) -> [String] {
        let term = search.trimmingCharacters(in: .whitespaces)
        return term.isEmpty ? list : list.filter { $0.localizedCaseInsensitiveContains(term) }
    }

    var body: some View {
        List {
            let typed = search.trimmingCharacters(in: .whitespaces)
            let all = VaccineCatalog.core + VaccineCatalog.lifestyle
            if !typed.isEmpty, !all.contains(where: { $0.caseInsensitiveCompare(typed) == .orderedSame }) {
                Section {
                    Button { pick(typed) } label: { Label("Use \"\(typed)\"", systemImage: "plus.circle.fill") }
                } footer: {
                    Text("Not on the list? Add it as typed.")
                }
            }
            let core = matches(VaccineCatalog.core)
            if !core.isEmpty {
                Section("Core (recommended for all dogs)") {
                    ForEach(core, id: \.self) { name in row(name) }
                }
            }
            let lifestyle = matches(VaccineCatalog.lifestyle)
            if !lifestyle.isEmpty {
                Section {
                    ForEach(lifestyle, id: \.self) { name in row(name) }
                } header: {
                    Text("Lifestyle (depends on where they live and play)")
                } footer: {
                    Text("Based on the AAHA Canine Vaccination Guidelines. Your vet decides what your dog needs.")
                }
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search or type a vaccine")
        .navigationTitle("Vaccine")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ name: String) -> some View {
        Button { pick(name) } label: {
            HStack {
                Text(name).foregroundStyle(Color.primary)
                Spacer()
                if selection == name { Image(systemName: "checkmark").foregroundStyle(Color.lokiMint) }
            }
        }
    }

    private func pick(_ name: String) {
        selection = name
        dismiss()
    }
}

enum WeightRange: String, CaseIterable, Identifiable {
    case month, threeMonths, sixMonths, year, all
    var id: String { rawValue }
    var title: String {
        switch self {
        case .month: return "1M"
        case .threeMonths: return "3M"
        case .sixMonths: return "6M"
        case .year: return "1Y"
        case .all: return "All"
        }
    }
    var days: Int? {
        switch self {
        case .month: return 30
        case .threeMonths: return 90
        case .sixMonths: return 180
        case .year: return 365
        case .all: return nil
        }
    }
}

/// Every weigh-in, grouped by month, kept forever. Swipe to delete a mistake.
/// Every weigh-in, by year, then by month. Tap a year or month to fold it up or open it.
struct WeightHistoryView: View {
    let dogID: UUID
    @Query(sort: \WeightEntry.date, order: .reverse) private var all: [WeightEntry]
    @Environment(\.modelContext) private var context
    @AppStorage(Units.key) private var metric = false
    /// Only this year and this month start open; the rest stay folded.
    @State private var openYears: Set<Int> = [Calendar.current.component(.year, from: .now)]
    @State private var openMonths: Set<Date> = [Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now]

    var body: some View {
        let cal = Calendar.current
        let entries = all.filter { $0.dogID == dogID }
        let years = Dictionary(grouping: entries) { cal.component(.year, from: $0.date) }
        List {
            ForEach(years.keys.sorted(by: >), id: \.self) { year in
                let inYear = years[year] ?? []
                let months = Dictionary(grouping: inYear) { cal.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
                Section(isExpanded: binding(year)) {
                    ForEach(months.keys.sorted(by: >), id: \.self) { month in
                        DisclosureGroup(isExpanded: binding(month)) {
                            let list = months[month] ?? []
                            ForEach(list) { entry in
                                HStack {
                                    Text(entry.date, format: .dateTime.month(.abbreviated).day())
                                    Spacer()
                                    Text(Format.weight(entry.pounds, metric: metric)).fontWeight(.semibold)
                                }
                            }
                            .onDelete { offsets in
                                for index in offsets { context.delete(list[index]) }
                                DataController.shared.save()
                            }
                        } label: {
                            HStack {
                                Text(month, format: .dateTime.month(.wide)).fontWeight(.semibold)
                                Spacer()
                                Text(summary(months[month] ?? [])).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text(String(year))
                        Spacer()
                        Text("\(inYear.count) weigh-in\(inYear.count == 1 ? "" : "s")")
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiGold, .lokiPeach, .lokiMint]))
        .navigationTitle("Weigh-ins")
    }

    /// The latest weight that month, and how many weigh-ins.
    private func summary(_ list: [WeightEntry]) -> String {
        guard let latest = list.max(by: { $0.date < $1.date }) else { return "" }
        return list.count == 1 ? Format.weight(latest.pounds, metric: metric)
            : "\(Format.weight(latest.pounds, metric: metric)) · \(list.count)"
    }

    private func binding(_ year: Int) -> Binding<Bool> {
        Binding(get: { openYears.contains(year) },
                set: { open in withAnimation { if open { openYears.insert(year) } else { openYears.remove(year) } } })
    }

    private func binding(_ month: Date) -> Binding<Bool> {
        Binding(get: { openMonths.contains(month) },
                set: { open in withAnimation { if open { openMonths.insert(month) } else { openMonths.remove(month) } } })
    }
}

/// A one-line heads-up on a dog's card.
struct CardNote {
    let text: String
    let symbol: String
    let urgent: Bool
}
