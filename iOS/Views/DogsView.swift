import SwiftUI
import SwiftData
import Charts

struct DogsView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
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

    private func row(_ dog: Dog) -> some View {
        HStack(spacing: 14) {
            Text(String(dog.name.prefix(1)))
                .font(.title2.weight(.heavy))
                .frame(width: 52, height: 52)
                .background(Color.lokiGold.opacity(0.22), in: Circle())
                .overlay(Circle().strokeBorder(Color.lokiGold.opacity(0.6), lineWidth: 2))
            VStack(alignment: .leading, spacing: 2) {
                Text(dog.name).font(.headline)
                Text([dog.breed.isEmpty ? nil : dog.breed, dog.size.title, "Goal \(dog.goalMinutes) min"].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.secondary)
        }
        .padding(16)
        .glassCard()
        .accessibilityElement(children: .combine)
    }
}

struct DogEditView: View {
    let dog: Dog?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name = ""
    @State private var breed = ""
    @State private var size: DogSize = .medium
    @State private var weight = 40.0
    @State private var color = ""
    @State private var hasBirthday = false
    @State private var birthday = Calendar.current.date(byAdding: .year, value: -3, to: .now) ?? .now
    @State private var goal = 60.0
    @State private var loaded = false
    @State private var confirmDelete = false
    @AppStorage(Units.key) private var metric = false
    @Query(sort: \WeightEntry.date) private var allWeights: [WeightEntry]

    private var advice: GoalAdvice { Goals.suggestion(size: size, birthday: hasBirthday ? birthday : nil) }

    var body: some View {
        Form {
            Section("About") {
                TextField("Name", text: $name)
                TextField("Breed (optional)", text: $breed)
                Picker("Size", selection: $size) {
                    ForEach(DogSize.allCases) { s in Text("\(s.title) (\(s.weightHint))").tag(s) }
                }
                Stepper(Format.weight(weight, metric: metric), value: $weight, in: 2...250)
                TextField("Color (optional)", text: $color)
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
            if let dog {
                weightSection(dog)
            }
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
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .confirmationDialog("Remove \(name)? Their activity history stays on this iPhone.", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let dog { context.delete(dog); DataController.shared.save() }
                dismiss()
            }
        }
        .onAppear(perform: load)
        .onChange(of: size) { _, _ in if dog == nil { goal = Double(advice.range.lowerBound) } }
    }

    @ViewBuilder
    private func weightSection(_ dog: Dog) -> some View {
        let entries = allWeights.filter { $0.dogID == dog.id }
        Section {
            if entries.count >= 2 {
                Chart(entries) { entry in
                    LineMark(x: .value("Date", entry.date), y: .value("Weight", metric ? entry.pounds * 0.453592 : entry.pounds))
                        .foregroundStyle(Color.lokiGold)
                        .interpolationMethod(.catmullRom)
                    PointMark(x: .value("Date", entry.date), y: .value("Weight", metric ? entry.pounds * 0.453592 : entry.pounds))
                        .foregroundStyle(Color.lokiGold)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 120)
                .accessibilityLabel("Weight over time")
            }
            ForEach(Array(entries.suffix(5).reversed())) { entry in
                HStack {
                    Text(entry.date, format: .dateTime.month(.abbreviated).day().year())
                    Spacer()
                    Text(Format.weight(entry.pounds, metric: metric)).fontWeight(.semibold)
                }
            }
            if entries.isEmpty {
                Text("Change the weight above and tap Save to start a history.").foregroundStyle(.secondary)
            }
        } header: {
            Text("Weight history")
        } footer: {
            Text("A new weigh-in is saved whenever the weight changes. It's included in the vet report.")
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let dog {
            name = dog.name; breed = dog.breed; size = dog.size; weight = dog.weightLb; color = dog.color
            if let b = dog.birthday { hasBirthday = true; birthday = b }
            goal = Double(dog.goalMinutes)
        } else {
            goal = Double(advice.range.lowerBound)
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let target = dog ?? {
            let d = Dog(name: trimmed)
            context.insert(d)
            return d
        }()
        target.name = trimmed
        target.breed = breed
        target.size = size
        target.weightLb = weight
        target.color = color
        target.birthday = hasBirthday ? birthday : nil
        target.goalMinutes = Int(goal)
        DataController.shared.logWeight(weight, for: target)
        DataController.shared.save()
        UserDefaults.standard.set(target.id.uuidString, forKey: Selection.key)
        dismiss()
    }
}
