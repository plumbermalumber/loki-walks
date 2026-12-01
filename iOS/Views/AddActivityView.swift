import SwiftUI
import SwiftData

/// For the times someone forgot to press Start.
struct AddActivityView: View {
    let preselected: Dog?

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]

    @State private var kind: ActivityKind = .walk
    @State private var start = Date.now.addingTimeInterval(-30 * 60)
    @State private var minutes = 30.0
    @State private var miles = 1.0
    @State private var bathroom: BathroomType = .pee
    @State private var selectedDogs: Set<UUID> = []
    @State private var walker = ""
    @State private var note = ""
    @AppStorage(Units.key) private var metric = false
    @AppStorage("walkerName") private var defaultWalker = ""

    var body: some View {
        Form {
            Section("What happened") {
                Picker("Activity", selection: $kind) {
                    ForEach(ActivityKind.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
                DatePicker("When", selection: $start, in: ...Date.now)
                if kind == .bathroom {
                    Picker("Type", selection: $bathroom) {
                        ForEach(BathroomType.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } else {
                    Stepper("\(Int(minutes)) min", value: $minutes, in: 1...240, step: 1)
                    if kind == .play {
                        TextField("What did you play? (optional)", text: $note)
                    }
                    if kind.tracksDistance {
                        Stepper(String(format: "%.1f \(Format.distanceUnit(metric: metric))", miles), value: $miles, in: 0...30, step: 0.1)
                    }
                }
            }
            Section("Who came along") {
                ForEach(dogs) { dog in
                    Toggle(dog.name, isOn: Binding(
                        get: { selectedDogs.contains(dog.id) },
                        set: { on in if on { selectedDogs.insert(dog.id) } else { selectedDogs.remove(dog.id) } }))
                }
                TextField("Walked by (optional)", text: $walker)
            }
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [kind.color, .lokiSky, .lokiLilac]))
        .navigationTitle("Add by hand")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }.disabled(selectedDogs.isEmpty)
            }
        }
        .onAppear {
            if let preselected { selectedDogs = [preselected.id] }
            if walker.isEmpty { walker = defaultWalker }
        }
    }

    private func save() {
        let seconds = kind.isTimed ? minutes * 60 : 0
        let record = ActivityRecord(
            dogIDs: Array(selectedDogs), kind: kind, start: start, end: start.addingTimeInterval(seconds),
            activeSeconds: seconds,
            distanceMeters: kind.tracksDistance ? miles * (metric ? 1000 : RewardEngine.metersPerMile) : 0,
            bathroom: kind == .bathroom ? bathroom : nil,
            source: .manual,
            walker: walker.trimmingCharacters(in: .whitespaces).isEmpty ? nil : walker,
            note: kind == .play && !note.trimmingCharacters(in: .whitespaces).isEmpty ? note.trimmingCharacters(in: .whitespaces) : nil)
        DataController.shared.insert(record)
        dismiss()
    }
}
