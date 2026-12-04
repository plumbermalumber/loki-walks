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
    @State private var showingReorder = false
    @State private var profileDog: Dog?
    @AppStorage(DogOrder.key) private var orderRaw = ""
    @AppStorage(Selection.key) private var selectedID = ""
    @AppStorage(Breeder.key) private var breeder = false
    /// Parents whose puppies are showing.
    @State private var openLitters: Set<UUID> = []

    private var ordered: [Dog] { DogOrder.sorted(dogs, raw: orderRaw) }

    /// With breeder mode on, puppies are tucked under a parent instead of listed on their own.
    private var topLevel: [Dog] {
        guard breeder else { return ordered }
        return ordered.filter { Breeder.home(of: $0, in: ordered) == nil }
    }

    private func litter(_ dog: Dog) -> [Dog] {
        guard breeder else { return [] }
        return ordered.filter { Breeder.home(of: $0, in: ordered)?.id == dog.id }
    }
    private var mainDog: Dog? { currentDog(dogs, selectedID: selectedID) }

    var body: some View {
        NavigationStack {
            ZStack {
                GlowBackground(colors: [.lokiGold, .lokiPeach, .lokiMint])
                ScrollView {
                    VStack(spacing: 12) {
                        PageTopBar {
                            PageTitle(text: "Dogs")
                        } trailing: {
                            if let dog = mainDog {
                                FanMenu(items: fanItems, triggerLabel: "\(dog.name)'s profile", openAction: { profileDog = dog }) {
                                    DogAvatar(dog: dog, size: 42)
                                }
                            }
                        }
                        ForEach(topLevel) { dog in
                            NavigationLink { DogEditView(dog: dog) } label: { row(dog) }
                                .buttonStyle(.plain)
                            let pups = litter(dog)
                            if !pups.isEmpty {
                                let open = openLitters.contains(dog.id)
                                VStack(spacing: 8) {
                                    LitterToggle(count: pups.count, open: open) {
                                        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                            if open { openLitters.remove(dog.id) } else { openLitters.insert(dog.id) }
                                        }
                                    }
                                    if open {
                                        ForEach(pups) { pup in
                                            NavigationLink { DogEditView(dog: pup) } label: { PuppyRow(dog: pup) }
                                                .buttonStyle(.plain)
                                                .transition(.move(edge: .top).combined(with: .opacity))
                                        }
                                    }
                                }
                                .padding(.leading, 28)
                                .padding(.top, -4)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingSettings) { NavigationStack { SettingsView(showsDone: true) } }
            .navigationDestination(item: $profileDog) { dog in DogEditView(dog: dog) }
            .sheet(isPresented: $showingAdd) { NavigationStack { DogEditView(dog: nil) } }
            .sheet(isPresented: $showingReorder) {
                NavigationStack { ReorderDogsView() }.presentationDetents([.medium, .large])
            }
        }
    }

    /// Tap the photo and these spring out to its left: add a dog, Settings, then rearrange.
    private var fanItems: [FanItem] {
        var items: [FanItem] = []
        if dogs.count > 1 {
            items.append(FanItem(id: "reorder", symbol: "arrow.up.arrow.down", label: "Rearrange dogs") { showingReorder = true })
        }
        items.append(FanItem(id: "settings", symbol: "gearshape", label: "Settings") { showingSettings = true })
        items.append(FanItem(id: "add", symbol: "plus", label: "Add a dog") { showingAdd = true })
        return items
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
    let dog: Dog?
    var width: CGFloat = 104
    var photoData: Data? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.21, style: .continuous)
        ZStack {
            if let data = photoData ?? dog?.photo, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [Color.lokiGold.opacity(0.35), Color.lokiPeach.opacity(0.2)], startPoint: .top, endPoint: .bottom)
                Text(String((dog?.name ?? "?").prefix(1)).uppercased())
                    .font(.system(size: width * 0.42, weight: .heavy))
            }
        }
        .frame(width: width, height: width * 4 / 3)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.lokiGold.opacity(0.6), lineWidth: 2))
        .accessibilityLabel("\(dog?.name ?? "Your dog")'s photo")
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
    @State private var mealsPerDay = 0
    @State private var mealAmount = 1.0
    @State private var mealUnit = "cup"
    @State private var foodName = ""
    @State private var mealTimes: [Date] = []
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
    @AppStorage(Breeder.key) private var breeder = false
    @Query(sort: \Dog.createdAt) private var allDogs: [Dog]

    // Page layout
    /// Every card starts folded each time the profile opens.
    @State private var openRaw = ""
    @AppStorage(DogArt.animateKey) private var animatePhoto = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var atTop = true
    @State private var photoFlash = false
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
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    photoHeader

                    if let dog, dog.isVisiting {
                        VisitingBanner(dog: dog)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .glassCard(radius: 24)
                    }

                    if aiEnabled && LocalAI.isAvailable {
                        Button { showingAI = true } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "sparkles").font(.title3).foregroundStyle(Color.lokiLilac)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Fill in with AI").font(.headline)
                                    Text("Scan a vet paper or type notes. You check everything first.")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                AIBadge()
                            }
                            .padding(16)
                            .glassCard(radius: 24)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    if let dog {
                        NavigationLink { DogHistoryView(dog: dog) } label: {
                            HStack {
                                HistoryPreview(dog: dog)
                                Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                            }
                            .padding(16)
                            .glassCard(radius: 24)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        // A real heading for the cards below, with one button to open or close them all.
                        HStack {
                            Text("Profile").font(.title2.weight(.heavy)).accessibilityAddTraits(.isHeader)
                            Spacer()
                            Button { setAll(open: !allOpen) } label: {
                                Label(allOpen ? "Close all" : "Open all",
                                      systemImage: allOpen ? "rectangle.compress.vertical" : "rectangle.expand.vertical")
                                    .font(.subheadline.weight(.bold))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .contentTransition(.symbolEffect(.replace))
                            }
                            .buttonStyle(.plain)
                            .glassChip()
                        }
                        .padding(.top, 8)
                    }

                    fold("about", "About", "pawprint.fill", tint: .lokiGold, summary: aboutSummary,
                         footer: "On their birthday LOKI says happy birthday, and any walk earns the Birthday Zoomies badge. An adoption day works too.") {
                        labeledField("Name", text: $name, hint: "Loki")
                        labeledField("Breed (optional)", text: $breed, hint: "Labrador, beagle mix...")
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Size")
                                Text(size.weightHint).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Picker("Size", selection: $size) {
                                ForEach(DogSize.allCases) { s in Text(s.title).tag(s) }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                        labeledField("Coat color (optional)", text: $color, hint: "Black and tan, brindle...")
                        choiceRow("Sex") {
                            Picker("Sex", selection: $sex) {
                                Text("Not set").tag("")
                                Text("Male").tag("Male")
                                Text("Female").tag("Female")
                            }
                        }
                        Toggle("Spayed or neutered", isOn: $neutered)
                        Toggle("Birthday", isOn: $hasBirthday.animation())
                        if hasBirthday {
                            DatePicker("Born", selection: $birthday, in: ...Date.now, displayedComponents: .date)
                        }
                    }

                    weightSection(dog)

                    goalSection

                    fold("health", "Health", "heart.text.square.fill", tint: .lokiCoral, summary: healthSummary,
                         footer: "All optional. Goes on the vet report and the sitter's care sheet.") {
                        labeledField("Microchip number", text: $microchip, hint: "Usually 15 digits, on the vet paper")
                            .keyboardType(.numbersAndPunctuation)
                        longField("Conditions or illnesses", text: $conditions, hint: "Hip dysplasia, diabetes...")
                        longField("Allergies", text: $allergies, hint: "Chicken, pollen...")
                        longField("Medications", text: $medications, hint: "Name, dose, how often")
                        longField("Behavior", text: $behavior, hint: "Nervous with strangers, hates nail trims...")
                    }

                    fold("feeding", "Feeding", "fork.knife", tint: .lokiPeach, summary: feedingSummaryText,
                         footer: "Goes on the sitter's care sheet, so they know exactly what to do.") {
                        feedingCard
                    }

                    fold("contacts", "Contacts", "phone.fill", tint: .lokiMint, summary: contactsSummary,
                         footer: "Handy for sitters: it's all on the care sheet too.") {
                        if let dog, hasAnyPhone {
                            NavigationLink { ContactsView(dog: dog) } label: {
                                linkRow("Call or text", symbol: "phone.arrow.up.right.fill", tint: .lokiMint)
                            }
                            .buttonStyle(.plain)
                        }
                        contactRow("Vet", name: $vetName, phone: $vetPhone, hint: "Clinic or vet")
                        contactRow("Emergency vet", name: $emergencyVetName, phone: $emergencyVetPhone, hint: "24-hour clinic")
                        contactRow("Backup person", name: $backupName, phone: $backupPhone, hint: "Neighbor, family")
                    }

                    if breeder, let dog {
                        fold("family", "Family", "person.2.fill", tint: .lokiGold, summary: Breeder.summary(of: dog, in: allDogs),
                             footer: "Breeder mode. Puppies show under their parents on the Dogs tab.") {
                            FamilyCard(dog: dog)
                        }
                    }

                    if let dog { vaccineSection(dog) }

                    if let dog {
                        fold("records", "Vet records", "doc.text.fill", tint: .lokiSky, summary: recordsSummary(dog),
                             footer: "Visit notes and photos of vet papers. Kept on this iPhone and in your own iCloud.") {
                            VetRecordRows(dog: dog)
                        }
                    }

                    if dog != nil {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Text("Remove \(name.isEmpty ? "dog" : name)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.lokiCoral)
                                .frame(maxWidth: .infinity)
                                .padding(14)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 80)
                .animation(.spring(response: 0.42, dampingFraction: 0.82), value: openRaw)
            }
            .scrollDismissesKeyboard(.interactively)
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
        .background(GlowBackground(colors: [.lokiGold, .lokiMint, .lokiSky]))
        .navigationTitle(dog == nil ? "New dog" : name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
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
        VStack(spacing: 12) {
            DogPhotoStage(id: dog?.id ?? Self.draftID, photo: photoData, size: 150,
                          fallback: AnyView(DogPortrait(dog: dog, width: 128, photoData: photoData)
                            .shadow(color: Color.lokiGold.opacity(0.4), radius: 16)))
                // A camera-shutter blink when the hopping starts or stops.
                .scaleEffect(photoFlash ? 0.9 : 1)
                .overlay {
                    RadialGradient(colors: [.white.opacity(0.95), .white.opacity(0)], center: .center, startRadius: 0, endRadius: 110)
                        .blendMode(.plusLighter)
                        .opacity(photoFlash ? 1 : 0)
                        .allowsHitTesting(false)
                }
                .frame(maxWidth: .infinity)
                // Tap the photo to crop it again.
                .onTapGesture {
                    if let data = photoData, let image = UIImage(data: data) { cropTarget = CropTarget(image: image) }
                }
                .accessibilityAction(named: "Crop photo") {
                    if let data = photoData, let image = UIImage(data: data) { cropTarget = CropTarget(image: image) }
                }
            HStack(spacing: 8) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    chip(photoData == nil ? "Add photo" : "Change photo", symbol: "camera.fill")
                }
                .buttonStyle(.plain)
                if photoData != nil && !reduceMotion { hopToggle }
            }
        }
        .padding(.top, 4)
        .id("top")
        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY > 40 } action: { atTop = $0 }
    }

    /// Says exactly what it does: let the dog hop around in their photo, or keep the photo still.
    /// The photo blinks like a camera shutter as it changes.
    private var hopToggle: some View {
        let dogName = name.isEmpty ? "them" : name
        return Button {
            withAnimation(.easeOut(duration: 0.12)) { photoFlash = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) {
                    animatePhoto.toggle()
                    photoFlash = false
                }
            }
        } label: {
            chip(animatePhoto ? "Hold still" : "Let \(dogName) hop",
                 symbol: animatePhoto ? "pause.fill" : "figure.run", tint: .lokiGold)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.6), trigger: animatePhoto)
        .accessibilityHint(animatePhoto ? "Keeps the photo still" : "Your dog hops around in their photo")
    }

    private func chip(_ title: String, symbol: String, tint: Color = .primary) -> some View {
        // Never cut off: full words if they fit, otherwise just the icon (the words stay for VoiceOver).
        ViewThatFits(in: .horizontal) {
            Label(title, systemImage: symbol)
                .fixedSize()
                .padding(.horizontal, 14).padding(.vertical, 9)
            Image(systemName: symbol)
                .frame(width: 38, height: 38)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(tint)
        .contentTransition(.symbolEffect(.replace))
        .glassChip()
        .accessibilityLabel(title)
    }

    // MARK: Folding cards

    private static let foldIDs = ["about", "weight", "goals", "health", "feeding", "contacts", "vaccines", "records"]

    private var openSections: Set<String> { Set(openRaw.split(separator: ",").map(String.init)) }

    /// A new dog shows everything. Existing dogs remember which cards were left open.
    private func isOpen(_ id: String) -> Bool { dog == nil || openSections.contains(id) }

    private var allOpen: Bool { Self.foldIDs.allSatisfy(openSections.contains) }

    private func toggle(_ id: String) {
        var set = openSections
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
        openRaw = set.sorted().joined(separator: ",")
    }

    private func setAll(open: Bool) {
        openRaw = open ? Self.foldIDs.joined(separator: ",") : ""
    }

    /// One glass card that folds: tap its title row to open or close it. Closed, it shows a one-line summary.
    @ViewBuilder
    private func fold<Content: View>(_ id: String, _ title: String, _ symbol: String, tint: Color, summary: String,
                                     footer: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        let open = isOpen(id)
        VStack(alignment: .leading, spacing: 0) {
            foldHeader(id, title, symbol, tint: tint, summary: summary)
            if open {
                VStack(alignment: .leading, spacing: 12) {
                    content()
                    if let footer {
                        Text(footer).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: -8)), removal: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    /// The title row of a folding card.
    @ViewBuilder
    private func foldHeader(_ id: String, _ title: String, _ symbol: String, tint: Color, summary: String) -> some View {
        let open = isOpen(id)
        let row = HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.16), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(.primary)
                if !open && !summary.isEmpty {
                    Text(summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if dog != nil {
                Image(systemName: "chevron.down")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(open ? 0 : -90))
            }
        }
        .padding(14)
        .contentShape(Rectangle())

        if dog == nil {
            row.accessibilityAddTraits(.isHeader)
        } else {
            Button { toggle(id) } label: { row }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: open)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(open ? "Open" : (summary.isEmpty ? "Folded" : "Folded. \(summary)"))
                .accessibilityHint(open ? "Folds this card" : "Opens this card")
                .accessibilityAddTraits(.isButton)
        }
    }

    // MARK: Rows

    /// A text box that sits nicely on glass.
    private func field(_ hint: String, text: Binding<String>) -> some View {
        TextField(hint, text: text)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// A small label above a text box, so every box says what it's for.
    private func labeledField(_ title: String, text: Binding<String>, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            field(hint, text: text)
        }
    }

    private func longField(_ title: String, text: Binding<String>, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            TextField(hint, text: text, axis: .vertical).lineLimit(1...4)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    /// A label on the left and a menu of choices on the right.
    private func choiceRow<Choice: View>(_ title: String, @ViewBuilder picker: () -> Choice) -> some View {
        HStack {
            Text(title)
            Spacer()
            picker().labelsHidden().pickerStyle(.menu)
        }
    }

    private func linkRow(_ title: String, symbol: String, tint: Color) -> some View {
        HStack {
            Label(title, systemImage: symbol).foregroundStyle(tint).font(.subheadline.weight(.semibold))
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func vaccineSection(_ dog: Dog) -> some View {
        let shots = allVaccines.filter { $0.dogID == dog.id }
        let overdue = shots.filter(\.isOverdue).count
        fold("vaccines", "Vaccines", "syringe.fill", tint: .lokiSky,
             summary: shots.isEmpty ? "None added yet" : (overdue > 0 ? "\(overdue) overdue" : "\(shots.count) on file"),
             footer: "Add a due date and LOKI reminds you a week before. Swipe a vaccine left, or touch and hold it, to delete it.") {
            ForEach(shots) { shot in
                SwipeDeleteRow {
                    context.delete(shot)
                    DataController.shared.save()
                    Reminders.rescheduleVaccines()
                } content: {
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
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityElement(children: .combine)
                }
            }
            Button { addingVaccine = true } label: { Label("Add vaccine", systemImage: "plus.circle.fill").font(.subheadline.weight(.semibold)) }
        }
    }

    /// The overall daily goal, plus optional targets for each activity and for bathroom trips.
    private var goalSection: some View {
        fold("goals", "Daily goals", "target", tint: .lokiMint,
             summary: "\(Int(goal)) active min a day\(targetCount > 0 ? " · \(targetCount) targets" : "")",
             footer: "Targets are optional and show as a line on the history chart. \(Disclaimers.exercise)") {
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
            DisclosureGroup(isExpanded: $showTargets.animation()) {
                VStack(alignment: .leading, spacing: 12) {
                    targetSlider(.walk, value: $walkGoal)
                    targetSlider(.jog, value: $jogGoal)
                    targetSlider(.play, value: $playGoal)
                    Stepper(value: $peeGoal, in: 0...15) {
                        targetLabel("Pees a day", peeGoal == 0 ? "Off" : "\(peeGoal)", tint: .lokiLilac)
                    }
                    Stepper(value: $poopGoal, in: 0...8) {
                        targetLabel("Poops a day", poopGoal == 0 ? "Off" : "\(poopGoal)", tint: .lokiLilac)
                    }
                }
                .padding(.top, 10)
            } label: {
                HStack {
                    Text("Targets for each activity").font(.subheadline.weight(.semibold))
                    Spacer()
                    if !showTargets && targetCount > 0 {
                        Text("\(targetCount) on").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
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
            HStack(spacing: 8) {
                field(hint, text: name)
                field("Phone", text: phone)
                    .keyboardType(.phonePad)
                    .frame(maxWidth: 140)
            }
        }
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
        fold("weight", "Weight", "scalemass.fill", tint: .lokiPeach,
             summary: Format.weight(weight, metric: metric) + (entries.count > 1 ? " · \(entries.count) weigh-ins" : ""),
             footer: "Each change is saved as a weigh-in, so you get a history over time.") {
            Stepper(Format.weight(weight, metric: metric), value: $weight, in: 2...250)
                .font(.headline)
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
                    linkRow("All weigh-ins (\(entries.count)), last \(last.date.formatted(.dateTime.month(.abbreviated).day()))",
                            symbol: "list.bullet", tint: .lokiGold)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Feeding

    private var mealTimesRaw: String {
        mealTimes.prefix(mealsPerDay).map { date -> String in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            return String((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
        }.joined(separator: ",")
    }

    private var feedingSummaryText: String {
        let plan = Feeding.plan(meals: mealsPerDay, amount: mealAmount, unit: mealUnit, food: foodName, times: mealTimesRaw)
        return plan.isEmpty ? (diet.isEmpty ? "Add meals, amounts and times" : diet) : plan
    }

    /// The usual times for a number of meals, so most people never have to touch them.
    private static func defaultTimes(_ meals: Int) -> [Int] {
        switch meals {
        case 1: return [8 * 60]
        case 2: return [7 * 60, 18 * 60]
        case 3: return [7 * 60, 12 * 60, 18 * 60]
        default: return (0..<meals).map { 7 * 60 + $0 * (12 * 60 / max(1, meals - 1)) }
        }
    }

    private func fitTimes(to meals: Int) {
        let defaults = Self.defaultTimes(meals)
        var times = mealTimes
        while times.count < meals {
            let minutes = defaults[times.count]
            times.append(Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now)
        }
        mealTimes = Array(times.prefix(max(meals, 0)))
    }

    @ViewBuilder
    private var feedingCard: some View {
        labeledField("Food", text: $foodName, hint: "Pro Plan Lamb and Rice")
        Stepper(value: Binding(get: { mealsPerDay }, set: { meals in
            withAnimation(.snappy) { mealsPerDay = meals; fitTimes(to: meals) }
        }), in: 0...6) {
            HStack {
                Text("Meals a day")
                Spacer()
                Text(mealsPerDay == 0 ? "Not set" : "\(mealsPerDay)").fontWeight(.bold)
                    .foregroundStyle(mealsPerDay == 0 ? Color.secondary : Color.lokiPeach)
                    .contentTransition(.numericText())
            }
        }
        if mealsPerDay > 0 {
            Stepper(value: $mealAmount, in: mealUnit == "g" ? 10...1000 : 0.25...10, step: mealUnit == "g" ? 10 : 0.25) {
                HStack {
                    Text("Each meal")
                    Spacer()
                    Text(Feeding.amountText(mealAmount, unit: mealUnit)).fontWeight(.bold).foregroundStyle(Color.lokiPeach)
                }
            }
            GlassSegmented(options: Feeding.units, selection: Binding(get: { mealUnit }, set: { unit in
                // Switching to or from grams resets to a sensible amount.
                if (unit == "g") != (mealUnit == "g") { mealAmount = unit == "g" ? 100 : 1 }
                mealUnit = unit
            }), title: { $0 == "g" ? "grams" : $0 + "s" }, tint: .lokiPeach)
                .accessibilityLabel("Measured in")
            ForEach(Array(mealTimes.prefix(mealsPerDay).enumerated()), id: \.offset) { item in
                DatePicker(mealsPerDay == 1 ? "Meal time" : "Meal \(item.offset + 1)",
                           selection: Binding(get: { mealTimes[item.offset] }, set: { mealTimes[item.offset] = $0 }),
                           displayedComponents: .hourAndMinute)
            }
        }
        longField("Treats and extras", text: $diet, hint: "One dental chew at night, no table food...")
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
            guard !duplicate else { continue }
            // No next date on the paper or in the notes: use the usual one from the guidelines.
            let hadBefore = existing.contains { $0.name.lowercased() == shot.name.lowercased() && $0.given < shot.given }
            let due = shot.due ?? VaccineCatalog.suggestedDue(name: shot.name, given: shot.given, hadBefore: hadBefore, birthday: target.birthday)
            context.insert(Vaccine(dogID: target.id, name: shot.name, given: shot.given, due: due,
                                   note: shot.due == nil && due != nil ? "Next date suggested from AAHA guidelines" : ""))
        }
        if let record {
            context.insert(VetRecord(dogID: target.id, date: record.visitDate ?? .now,
                                     title: record.visitTitle.isEmpty ? "Vet visit" : record.visitTitle,
                                     notes: record.recordNotes, image: photo, readByAI: true))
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
            mealsPerDay = dog.mealsPerDay; mealUnit = dog.mealUnit.isEmpty ? "cup" : dog.mealUnit
            mealAmount = dog.mealAmount > 0 ? dog.mealAmount : (mealUnit == "g" ? 100 : 1)
            foodName = dog.foodName
            mealTimes = Feeding.times(dog.mealTimes).map {
                Calendar.current.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: .now) ?? .now
            }
            fitTimes(to: mealsPerDay)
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
        target.mealsPerDay = mealsPerDay
        target.mealAmount = mealsPerDay > 0 ? mealAmount : 0
        target.mealUnit = mealUnit
        target.foodName = foodName
        target.mealTimes = mealsPerDay > 0 ? mealTimesRaw : ""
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
    @State private var dueTouched = false
    @Query private var allVaccines: [Vaccine]

    private var suggestion: Date? {
        let had = allVaccines.contains { $0.dogID == dog.id && $0.name.lowercased() == name.lowercased() && $0.given < given }
        return VaccineCatalog.suggestedDue(name: name, given: given, hadBefore: had, birthday: dog.birthday)
    }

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
                    DatePicker("Due", selection: Binding(get: { due }, set: { due = $0; dueTouched = true }), displayedComponents: .date)
                }
                TextField("Note (optional)", text: $note, axis: .vertical).lineLimit(1...3)
            } footer: {
                Text(suggestion != nil && !dueTouched
                     ? "LOKI reminds you a week before the due date. \(VaccineCatalog.dueNote)"
                     : "LOKI reminds you a week before the due date.")
            }
        }
        .onChange(of: name) { _, _ in applySuggestion() }
        .onChange(of: given) { _, _ in applySuggestion() }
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

    /// Fills in the usual next date for the vaccine picked, unless the person already set one.
    private func applySuggestion() {
        guard !dueTouched, let suggestion else { return }
        withAnimation { hasDue = true; due = suggestion }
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
    /// When the next dose is usually due, from the AAHA 2022 Canine Vaccination Guidelines.
    /// Puppies under 16 weeks get boosters every 3 to 4 weeks. For adults: rabies and DHPP are
    /// boosted 1 year after the first dose, then every 3 years. Leptospirosis, Bordetella,
    /// canine influenza and Lyme are yearly. Local law can require a yearly rabies shot, and the
    /// vet always has the final say, so this is only a suggestion the person can change.
    static func suggestedDue(name: String, given: Date, hadBefore: Bool, birthday: Date?) -> Date? {
        let n = name.lowercased()
        let cal = Calendar.current
        if let birthday, let weeks = cal.dateComponents([.weekOfYear], from: birthday, to: given).weekOfYear, weeks < 16,
           !n.contains("rabies") {
            return cal.date(byAdding: .weekOfYear, value: 3, to: given)
        }
        let threeYear = ["rabies", "dhpp", "dapp", "da2pp", "distemper", "parvo", "adenovirus", "hepatitis"]
        let yearly = ["lepto", "bordetella", "kennel", "influenza", "flu", "lyme", "parainfluenza"]
        if threeYear.contains(where: { n.contains($0) }) {
            return cal.date(byAdding: .year, value: hadBefore ? 3 : 1, to: given)
        }
        if yearly.contains(where: { n.contains($0) }) {
            return cal.date(byAdding: .year, value: 1, to: given)
        }
        return nil
    }

    static let dueNote = "Suggested from the AAHA vaccine guidelines. Your vet or local law may set a different date."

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
