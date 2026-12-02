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
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { SettingsView() } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAdd = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add a dog")
                }
            }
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
            Text("Last \(poop ? "poop" : "pee") \(date.map { Format.ago($0).lowercased() } ?? "not logged yet")")
                .fixedSize(horizontal: false, vertical: true)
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
        HStack(spacing: 20) {
            DogAvatar(dog: dog, size: 104)
                .shadow(color: Color.lokiGold.opacity(0.35), radius: 12)
            let facts = cardFacts(dog)
            VStack(alignment: .leading, spacing: 6) {
                Text(dog.name).font(.title.weight(.heavy))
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
            Image(systemName: "chevron.right").font(.headline).foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .padding(24)
        .frame(minHeight: 160)
        .glassCard(radius: 32)
        .accessibilityElement(children: .combine)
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

    @State private var loaded = false
    @State private var confirmDelete = false
    @State private var addingVaccine = false
    @AppStorage(Units.key) private var metric = false
    @Query(sort: \WeightEntry.date) private var allWeights: [WeightEntry]
    @Query(sort: \Vaccine.given, order: .reverse) private var allVaccines: [Vaccine]

    private var advice: GoalAdvice { Goals.suggestion(size: size, birthday: hasBirthday ? birthday : nil) }

    var body: some View {
        Form {
            photoHeader

            if let dog, dog.isVisiting {
                Section { VisitingBanner(dog: dog) }
            }

            Section("About") {
                TextField("Name", text: $name)
                TextField("Breed (optional)", text: $breed)
                Picker("Size", selection: $size) {
                    ForEach(DogSize.allCases) { s in Text("\(s.title) (\(s.weightHint))").tag(s) }
                }
                TextField("Color (optional)", text: $color)
            }

            Section {
                Stepper(Format.weight(weight, metric: metric), value: $weight, in: 2...250)
            } header: {
                Text("Weight")
            } footer: {
                Text("When you change the weight and save, it's added as a weigh-in to Today's log and the weight history below.")
            }

            Section {
                Toggle("Add birthday", isOn: $hasBirthday.animation())
                if hasBirthday {
                    DatePicker("Birthday", selection: $birthday, in: ...Date.now, displayedComponents: .date)
                }
            } header: {
                Label("Birthday", systemImage: "birthday.cake.fill")
            } footer: {
                Text("On the day, LOKI says happy birthday, and any walk, jog or play earns the Birthday Zoomies badge. Not sure of the exact date? An adoption day works too.")
            }

            Section {
                Picker("Sex", selection: $sex) {
                    Text("Not set").tag("")
                    Text("Male").tag("Male")
                    Text("Female").tag("Female")
                }
                Toggle("Spayed or neutered", isOn: $neutered)
                TextField("Microchip number", text: $microchip)
                    .keyboardType(.numbersAndPunctuation)
                longField("Known conditions or illnesses", text: $conditions, hint: "Hip dysplasia, diabetes...")
                longField("Allergies", text: $allergies, hint: "Chicken, pollen...")
                longField("Medications", text: $medications, hint: "Name, dose, how often")
                longField("Behavior notes", text: $behavior, hint: "Nervous with strangers, hates nail trims...")
                longField("Diet", text: $diet, hint: "Food, amount, treats")
            } header: {
                Label("Health profile", systemImage: "heart.text.square.fill")
            } footer: {
                Text("All optional. It goes on page 1 of the vet report, so your vet knows who's coming in before you arrive.")
            }

            Section("Vet") {
                TextField("Clinic or vet name", text: $vetName)
                TextField("Phone", text: $vetPhone).keyboardType(.phonePad)
            }

            if let dog { vaccineSection(dog) }

            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Daily goal").font(.headline)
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
            } footer: {
                Text(Disclaimers.exercise)
            }

            if let dog { weightSection(dog) }

            if dog != nil {
                Section {
                    Button("Remove dog", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiGold, .lokiMint, .lokiSky]))
        .navigationTitle(dog == nil ? "New dog" : name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if dog == nil {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            if dog != nil {
                // Settings lives here too, so it's always one tap away.
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { SettingsView() } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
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
        }
        .listRowBackground(Color.clear)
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
        Section {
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
        } header: {
            Label("Vaccines", systemImage: "syringe.fill")
        } footer: {
            Text("Add a due date and LOKI reminds you a week before. Records go on page 1 of the vet report.")
        }
    }

    @ViewBuilder
    private func weightSection(_ dog: Dog) -> some View {
        let entries = allWeights.filter { $0.dogID == dog.id }
        let span = (entries.last?.date ?? .now).timeIntervalSince(entries.first?.date ?? .now) / 86_400
        // Range buttons appear only once there's enough history for them to matter.
        let ranges = WeightRange.allCases.filter { $0 == .all || span > Double($0.days ?? 0) }
        let shown = entries.filter { entry in
            guard let days = weightRange.days, ranges.count > 1 else { return true }
            return entry.date >= (Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast)
        }
        Section {
            if ranges.count > 1 {
                Picker("Range", selection: $weightRange.animation(.snappy)) {
                    ForEach(ranges) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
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
            if let last = entries.last {
                HStack {
                    Text("Latest")
                    Spacer()
                    Text("\(Format.weight(last.pounds, metric: metric)) · \(last.date.formatted(date: .abbreviated, time: .omitted))")
                        .fontWeight(.semibold)
                }
                NavigationLink {
                    WeightHistoryView(dogID: dog.id)
                } label: {
                    Text("All weigh-ins (\(entries.count))")
                }
            } else {
                Text("Change the weight above to start a history.").foregroundStyle(.secondary)
            }
        } header: {
            Text("Weight history")
        }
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
        } else {
            goal = Double(advice.range.lowerBound)
        }
    }

    private func save() {
        persist()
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
