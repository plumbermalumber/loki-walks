import SwiftUI
import SwiftData
import Charts

struct VetView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Query private var activities: [Activity]
    @AppStorage(Selection.key) private var selectedID = ""

    @State private var days = 7
    @State private var includeProfile = true
    @State private var includeActivity = true
    @State private var includeBathroom = true
    @State private var includeWeight = true
    @State private var includeHealth = true
    @State private var audience: ShareAudience = .vet
    @State private var pdfURL: URL?
    @State private var showingOptions = false
    @State private var showingSettings = false
    @State private var showingHelp = false
    @State private var showingProfile = false
    @State private var showingHousehold = false
    /// With more than one dog: which ones go in the PDF. Empty means just the dog picked up top.
    @State private var chosenIDs: Set<UUID> = []

    /// The dogs in the PDF, in the usual order.
    private var chosen: [Dog] {
        guard dogs.count > 1, !chosenIDs.isEmpty else { return dog.map { [$0] } ?? [] }
        return dogs.filter { chosenIDs.contains($0.id) }
    }

    /// Tap the photo and these spring out to its left: Settings, then Help.
    private var fanItems: [FanItem] {
        // Settings is always the last one out, at the far end, on every page.
        [FanItem(id: "settings", symbol: "gearshape", label: "Settings") { showingSettings = true },
         FanItem(id: "help", symbol: "questionmark.bubble", label: "Help, feedback and privacy") { showingHelp = true },
         FanItem(id: "household", symbol: "square.and.arrow.up", label: "Share with your household") { showingHousehold = true }]
    }

    private var includedCount: Int {
        [includeHealth, includeProfile, includeActivity, includeBathroom, includeWeight].filter { $0 }.count
    }
    @AppStorage(Units.key) private var metric = false

    private var dog: Dog? { currentDog(dogs, selectedID: selectedID) }

    var body: some View {
        NavigationStack {
            ZStack {
                GlowBackground(colors: [.lokiLilac, .lokiSky, .lokiMint])
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        PageTopBar {
                            PageTitle(text: "Share")
                        } trailing: {
                            if let dog {
                                FanMenu(items: fanItems, triggerLabel: "\(dog.name)'s profile", openAction: { showingProfile = true }) {
                                    DogAvatar(dog: dog, size: 42)
                                }
                            }
                        }
                        GlassSegmented(options: ShareAudience.allCases, selection: $audience, title: { $0.title }, tint: .lokiLilac)
                            .accessibilityLabel("Who it's for")
                        if dogs.count > 1 { dogPicker }
                        let lendable = chosen.filter { !$0.isVisiting }
                        if audience == .sitter, !lendable.isEmpty {
                            // Sitter has LOKI: lend the dogs. No LOKI: the care sheet PDF below.
                            LendToSitterCard(dogs: lendable)
                            Text("No LOKI? Send a care sheet instead")
                                .font(.headline).padding(.top, 6)
                        }
                        GlassSegmented(options: [7, 30, 90, 365], selection: $days,
                                       title: { $0 == 365 ? "1 year" : "\($0) days" }, tint: .lokiSky)
                            .accessibilityLabel("Range")

                        // What goes in the PDF, folded away until needed.
                        DisclosureGroup(isExpanded: $showingOptions.animation()) {
                            VStack(spacing: 0) {
                                Toggle("Health profile and vaccines", isOn: $includeHealth).padding(.vertical, 8)
                                Divider().overlay(.white.opacity(0.08))
                                Toggle("Dog profile line", isOn: $includeProfile).padding(.vertical, 8)
                                Divider().overlay(.white.opacity(0.08))
                                Toggle("Walks, jogs and play", isOn: $includeActivity).padding(.vertical, 8)
                                Divider().overlay(.white.opacity(0.08))
                                Toggle("Bathroom log", isOn: $includeBathroom).padding(.vertical, 8)
                                Divider().overlay(.white.opacity(0.08))
                                Toggle("Weight history", isOn: $includeWeight).padding(.vertical, 8)
                            }
                            .padding(.top, 6)
                        } label: {
                            HStack {
                                Text("What's included").font(.headline)
                                Spacer()
                                Text("\(includedCount) of 5").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .padding(16)
                        .glassCard()

                        if let dog = chosen.first {
                            if includeHealth {
                                healthPage(dog, screen: true)
                                    .clipShape(RoundedRectangle(cornerRadius: 20))
                                    .accessibilityLabel("Health profile page preview")
                            }
                            report(dog, screen: true)
                                .clipShape(RoundedRectangle(cornerRadius: 20))
                                .accessibilityLabel("Report preview")

                            if let pdfURL {
                                ShareLink(item: pdfURL) {
                                    Label("Send or save PDF", systemImage: "square.and.arrow.up")
                                }
                                .buttonStyle(TintedButtonStyle())
                            }
                            if chosen.count > 1 {
                                Text("Showing \(dog.name). The PDF has all \(chosen.count) dogs, one after another.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Text("The PDF is made on this iPhone. You choose where it goes: Mail, Messages, AirDrop or Files.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
                // Scrolling down tucks the tab bar away, scrolling up brings it back.
                .tucksTabBar()
            }
            .navigationTitle("Share")
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingSettings) { NavigationStack { SettingsView(showsDone: true) } }
            .sheet(isPresented: $showingHelp) { NavigationStack { SupportView(showsDone: true) } }
            .sheet(isPresented: $showingHousehold) {
                NavigationStack {
                    HouseholdView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) { Button("Done") { showingHousehold = false } }
                        }
                }
            }
            .sheet(isPresented: $showingProfile) {
                if let dog { NavigationStack { DogEditView(dog: dog, showsClose: true) } }
            }
            .onChange(of: audience) { _, who in
                // Sensible defaults for each reader. Every switch can still be changed.
                withAnimation {
                    includeHealth = true
                    includeProfile = true
                    includeActivity = who == .vet
                    includeBathroom = true
                    includeWeight = who == .vet
                }
            }
            .task(id: settingsKey) { makePDF() }
        }
    }

    /// "Which dogs?": one, all, or any mix. Shown when there's more than one dog.
    private var dogPicker: some View {
        let inPDF = Set(chosen.map(\.id))
        let all = inPDF.count == dogs.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Which dogs").font(.headline)
                Spacer()
                Button(all ? "Just \(dog?.name ?? "one")" : "All \(dogs.count)") {
                    withAnimation(.snappy) {
                        chosenIDs = all ? [] : Set(dogs.map(\.id))
                    }
                }
                .font(.subheadline.weight(.bold))
                .buttonStyle(.plain)
                .foregroundStyle(Color.lokiSky)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                ForEach(dogs) { item in
                    dogChip(item, on: inPDF.contains(item.id), current: inPDF)
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    private func dogChip(_ item: Dog, on: Bool, current: Set<UUID>) -> some View {
        Button {
            var next = current
            if on { next.remove(item.id) } else { next.insert(item.id) }
            // At least one dog always stays in.
            guard !next.isEmpty else { return }
            withAnimation(.snappy) { chosenIDs = next }
        } label: {
            HStack(spacing: 6) {
                DogAvatar(dog: item, size: 24)
                Text(item.name).font(.subheadline.weight(on ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(on ? Color.lokiSky.opacity(0.25) : Color.white.opacity(0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(on ? Color.lokiSky.opacity(0.7) : Color.white.opacity(0.12)))
            .opacity(on ? 1 : 0.7)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var settingsKey: String {
        "\(chosen.map(\.id.uuidString).joined())-\(days)-\(includeProfile)-\(includeActivity)-\(includeBathroom)-\(includeWeight)-\(includeHealth)-\(audience.rawValue)-\(metric)-\(activities.count)"
    }

    private func report(_ dog: Dog, screen: Bool = false) -> VetReport {
        let since = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: .now)) ?? .now
        let records = activities.filter { $0.dogIDs.contains(dog.id) && $0.start >= since }.map(\.record)
        return VetReport(
            name: dog.name, breed: dog.breed, size: dog.size, weightLb: dog.weightLb,
            birthday: dog.birthday, goal: dog.goalMinutes, since: since, days: days, records: records,
            includeProfile: includeProfile, includeActivity: includeActivity, includeBathroom: includeBathroom,
            includeWeight: includeWeight, weights: DataController.shared.weights(for: dog.id).filter { $0.date >= since }.map { (date: $0.date, pounds: $0.pounds) },
            metric: metric, screen: screen)
    }

    /// A plain-language routine from the last 30 days, for sitters.
    private func routine(for dog: Dog) -> [String] {
        let cal = Calendar.current
        guard let since = cal.date(byAdding: .day, value: -30, to: .now) else { return [] }
        let recent = activities.filter { $0.dogIDs.contains(dog.id) && $0.start >= since }.map(\.record)
        var lines = ["About \(dog.goalMinutes) minutes of activity a day."]
        let targets = [(ActivityKind.walk, dog.walkGoalMinutes), (.jog, dog.jogGoalMinutes), (.play, dog.playGoalMinutes)]
            .filter { $0.1 > 0 }.map { "\($0.1) min \($0.0.title.lowercased())" }
        if !targets.isEmpty { lines.append("Aim for \(targets.joined(separator: ", ")).") }
        let walks = recent.filter { $0.kind == .walk }
        if !walks.isEmpty {
            let perDay = Double(walks.count) / 30
            let hours = Dictionary(grouping: walks) { cal.component(.hour, from: $0.start) }
                .sorted { $0.value.count > $1.value.count }.prefix(3).map(\.key).sorted()
            let times = hours.map { hour in
                (cal.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now).formatted(date: .omitted, time: .shortened)
            }
            lines.append(String(format: "Usually %.0f walk%@ a day, often around %@.", max(1, perDay.rounded()),
                                perDay.rounded() > 1 ? "s" : "", times.joined(separator: ", ")))
        }
        let bathroom = recent.filter { $0.kind == .bathroom }
        if !bathroom.isEmpty {
            lines.append(String(format: "Bathroom breaks: about %.0f a day.", (Double(bathroom.count) / 30).rounded()))
        }
        if recent.contains(where: { $0.kind == .play }) {
            let notes = Set(recent.compactMap(\.note)).prefix(3)
            lines.append(notes.isEmpty ? "Loves a play session." : "Favorite games: \(notes.joined(separator: ", ")).")
        }
        return lines
    }

    private func healthPage(_ dog: Dog, screen: Bool = false) -> HealthPage {
        HealthPage(
            name: dog.name, photo: dog.photo, breed: dog.breed, size: dog.size, color: dog.color,
            sex: dog.sex, neutered: dog.neutered, birthday: dog.birthday, weightLb: dog.weightLb,
            microchip: dog.microchip, conditions: dog.conditions, allergies: dog.allergies,
            medications: dog.medications, behavior: dog.behaviorSummary, diet: dog.feedingSummary,
            vetName: dog.vetName, vetPhone: dog.vetPhone,
            emergencyVetName: dog.emergencyVetName, emergencyVetPhone: dog.emergencyVetPhone,
            backupName: dog.backupName, backupPhone: dog.backupPhone,
            vaccines: DataController.shared.vaccines(for: dog.id).map { (name: $0.name, given: $0.given, due: $0.due) },
            metric: metric,
            audience: audience,
            routine: routine(for: dog),
            screen: screen)
    }

    /// Builds a PDF: page 1 is the health profile (if included), then the activity report.
    @MainActor
    private func makePDF() {
        let picked = chosen
        guard let first = picked.first else { pdfURL = nil; return }
        let who = picked.count == 1 ? first.name
            : (picked.count <= 3 ? picked.map(\.name).joined(separator: ", ") : "\(picked.count) dogs")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(who) \(audience == .vet ? "vet report" : "care sheet").pdf")
        var firstBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let pdf = CGContext(url as CFURL, mediaBox: &firstBox, nil) else { pdfURL = nil; return }

        func addPage<V: View>(_ view: V) {
            let renderer = ImageRenderer(content: view.frame(width: 612))
            renderer.render { size, draw in
                // Each page is exactly as tall as its content, so there's no empty space
                // whether it's printed, read in an email, or opened on a phone.
                var box = CGRect(x: 0, y: 0, width: 612, height: size.height)
                let boxData = NSData(bytes: &box, length: MemoryLayout<CGRect>.size)
                pdf.beginPDFPage([kCGPDFContextMediaBox as String: boxData] as CFDictionary)
                draw(pdf)
                pdf.endPDFPage()
            }
        }

        // One dog after another: health profile, then the report.
        for dog in picked {
            if includeHealth { addPage(healthPage(dog)) }
            addPage(report(dog))
        }
        pdf.closePDF()
        // Health details: locked whenever the iPhone is locked.
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        pdfURL = url
    }
}

/// The printable report. Light colors so it prints well.
struct VetReport: View {
    let name: String
    let breed: String
    let size: DogSize
    let weightLb: Double
    let birthday: Date?
    let goal: Int
    let since: Date
    let days: Int
    let records: [ActivityRecord]
    let includeProfile: Bool
    let includeActivity: Bool
    let includeBathroom: Bool
    let includeWeight: Bool
    let weights: [(date: Date, pounds: Double)]
    let metric: Bool
    /// true: the on-screen preview, styled like the rest of the app. false: the white printable page.
    var screen = false
    private var pal: PagePalette { PagePalette(screen: screen) }

    private var timed: [ActivityRecord] { records.filter { $0.kind.isTimed } }
    private var bathroom: [ActivityRecord] { records.filter { $0.kind == .bathroom } }

    private var dailyMinutes: [Int] {
        (0..<days).map { offset in
            let day = Calendar.current.date(byAdding: .day, value: offset, to: since) ?? since
            return RewardEngine.minutes(on: day, in: records)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(name): activity report").font(.system(size: 20, weight: .heavy))
                Spacer()
                Text("\(since.formatted(date: .abbreviated, time: .omitted)) to \(Date.now.formatted(date: .abbreviated, time: .omitted))")
                    .font(.system(size: 11))
            }
            Rectangle().fill(pal.ink).frame(height: 2)

            if includeProfile {
                Text(profileLine).font(.system(size: 12))
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                if includeActivity {
                    stat("\(dailyMinutes.reduce(0, +) / max(1, days)) min", "Avg active per day")
                    stat("\(dailyMinutes.filter { $0 >= goal }.count) of \(days)", "Days goal met")
                    stat(Format.distance(timed.reduce(0) { $0 + $1.distanceMeters }, metric: metric), "Total distance")
                    stat("\(timed.count)", "Sessions (walk \(count(.walk)), jog \(count(.jog)), play \(count(.play)))")
                }
                if includeBathroom {
                    stat(String(format: "%.1f per day", Double(bathroom.count) / Double(max(1, days))), "Bathroom trips")
                    stat("\(bathroom.filter { $0.bathroom == .pee }.count) / \(bathroom.filter { $0.bathroom == .poop }.count)", "Pee / poop")
                }
            }

            if includeWeight, let first = weights.first, let last = weights.last {
                // A small chart and a summary instead of a list, so it stays short no matter how long the history gets.
                Text("Weight").font(.system(size: 13, weight: .bold)).padding(.top, 4)
                Text(weightLine(first: first.pounds, last: last.pounds, since: first.date))
                    .font(.system(size: 11))
                if weights.count >= 2 {
                    Chart(Array(weights.enumerated()), id: \.offset) { _, w in
                        LineMark(x: .value("Date", w.date), y: .value("Weight", metric ? w.pounds * 0.453592 : w.pounds))
                            .foregroundStyle(pal.ink)
                        PointMark(x: .value("Date", w.date), y: .value("Weight", metric ? w.pounds * 0.453592 : w.pounds))
                            .foregroundStyle(pal.ink)
                            .symbolSize(18)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 110)
                    let low = weights.map { $0.pounds }.min() ?? first.pounds
                    let high = weights.map { $0.pounds }.max() ?? first.pounds
                    Text("\(weights.count) weigh-ins · lowest \(Format.weight(low, metric: metric)) · highest \(Format.weight(high, metric: metric))")
                        .font(.system(size: 10)).foregroundStyle(pal.muted)
                }
            }

            Text(Disclaimers.goals)
                .font(.system(size: 9)).foregroundStyle(pal.muted).padding(.top, 6)
        }
        .padding(screen ? 20 : 32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PageStyle(screen: screen))
    }

    private var profileLine: String {
        var parts: [String] = []
        if !breed.isEmpty { parts.append(breed) }
        parts.append(size.title)
        parts.append(Format.weight(weightLb, metric: metric))
        if let months = Goals.ageInMonths(birthday: birthday) {
            parts.append(months < 12 ? "\(months) months" : "\(months / 12) yrs")
        }
        parts.append("Goal \(goal) min a day")
        return parts.joined(separator: " · ")
    }

    private func weightLine(first: Double, last: Double, since: Date) -> String {
        let change = last - first
        let sign = change > 0 ? "+" : (change < 0 ? "-" : "")
        let amount = Format.weight(abs(change), metric: metric)
        return "Now \(Format.weight(last, metric: metric)). Change since \(since.formatted(date: .abbreviated, time: .omitted)): \(sign)\(amount)."
    }

    private func count(_ kind: ActivityKind) -> Int { records.filter { $0.kind == kind }.count }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 17, weight: .heavy))
            Text(label).font(.system(size: 10)).foregroundStyle(pal.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(pal.tile, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Page 1 of the vet report: who this dog is, before any numbers.
/// Who the shared PDF is for.
enum ShareAudience: String, CaseIterable, Identifiable {
    case vet, sitter
    var id: String { rawValue }
    var title: String { self == .vet ? "Vet" : "Sitter" }
    var blurb: String {
        self == .vet
            ? "Everything they'll ask. Minus the sock incident."
            : "For a sitter, walker, family or friend: routine, food, meds, quirks and who to call."
    }
}

/// Page 1: who this dog is. Compact: empty fields are left out instead of saying "Not provided",
/// and the things a vet or sitter must not miss (allergies, medications, conditions) come first.
struct HealthPage: View {
    let name: String
    let photo: Data?
    let breed: String
    let size: DogSize
    let color: String
    let sex: String
    let neutered: Bool
    let birthday: Date?
    let weightLb: Double
    let microchip: String
    let conditions: String
    let allergies: String
    let medications: String
    let behavior: String
    let diet: String
    let vetName: String
    let vetPhone: String
    var emergencyVetName = ""
    var emergencyVetPhone = ""
    var backupName = ""
    var backupPhone = ""
    let vaccines: [(name: String, given: Date, due: Date?)]
    let metric: Bool
    var audience: ShareAudience = .vet
    /// Plain-language daily routine, for sitters.
    var routine: [String] = []
    /// true: the on-screen preview, styled like the rest of the app. false: the white printable page.
    var screen = false
    private var pal: PagePalette { PagePalette(screen: screen) }

    private func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Rectangle().fill(pal.ink).frame(height: 2)

            mustKnow

            let notes = [("Behavior", behavior), ("Feeding", diet)].filter { !clean($0.1).isEmpty }
            if !notes.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                        box(note.0) { Text(clean(note.1)).font(.system(size: 11)) }
                    }
                }
            }

            if audience == .sitter && !routine.isEmpty {
                box("Daily routine") {
                    ForEach(routine, id: \.self) { line in
                        Text("• \(line)").font(.system(size: 11))
                    }
                }
            }

            if !vaccines.isEmpty {
                box("Vaccines") {
                    ForEach(Array(vaccines.enumerated()), id: \.offset) { _, shot in
                        HStack(spacing: 8) {
                            Text(shot.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(shot.given.formatted(date: .abbreviated, time: .omitted))
                                .font(.system(size: 10)).foregroundStyle(pal.muted)
                            Text(shot.due.map { $0 < .now ? "OVERDUE" : "Due \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "")
                                .font(.system(size: 10, weight: (shot.due ?? .distantFuture) < .now ? .bold : .regular))
                                .frame(width: 100, alignment: .trailing)
                        }
                    }
                }
            }

            let contacts = [("Vet", vetName, vetPhone), ("Emergency vet", emergencyVetName, emergencyVetPhone),
                            ("Backup person", backupName, backupPhone)]
                .filter { !clean($0.1).isEmpty || !clean($0.2).isEmpty }
            if !contacts.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(contacts.enumerated()), id: \.offset) { _, c in
                        box(c.0) {
                            if !clean(c.1).isEmpty { Text(clean(c.1)).font(.system(size: 11, weight: .semibold)) }
                            if !clean(c.2).isEmpty { Text(clean(c.2)).font(.system(size: 11)) }
                        }
                    }
                }
            }

            Text("Provided by the owner. Not a medical record.")
                .font(.system(size: 9)).foregroundStyle(pal.muted)
        }
        .padding(screen ? 18 : 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PageStyle(screen: screen))
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            if let photo, let image = UIImage(data: photo) {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: 60, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name).font(.system(size: 24, weight: .heavy))
                    Spacer()
                    Text("\(audience == .vet ? "Health profile" : "Care sheet") · \(Date.now.formatted(date: .abbreviated, time: .omitted))")
                        .font(.system(size: 10)).foregroundStyle(pal.muted)
                }
                Text(facts).font(.system(size: 11))
                if !clean(microchip).isEmpty {
                    Text("Microchip \(clean(microchip))").font(.system(size: 10)).foregroundStyle(pal.muted)
                }
            }
        }
    }

    /// Breed, sex, age, weight, color, size on one line.
    private var facts: String {
        var parts: [String] = []
        if !clean(breed).isEmpty { parts.append(clean(breed)) }
        if !sex.isEmpty { parts.append(sex + (neutered ? " (fixed)" : "")) } else if neutered { parts.append("Spayed/neutered") }
        if let months = Goals.ageInMonths(birthday: birthday) {
            let born = birthday.map { ", born \($0.formatted(.dateTime.month(.abbreviated).year()))" } ?? ""
            parts.append((months < 12 ? "\(months) mo" : "\(months / 12) yrs") + born)
        }
        parts.append(Format.weight(weightLb, metric: metric))
        if !clean(color).isEmpty { parts.append(clean(color)) }
        parts.append(size.title)
        return parts.joined(separator: " · ")
    }

    /// Allergies, medications and conditions, side by side. One line if there are none.
    @ViewBuilder
    private var mustKnow: some View {
        let items = [("Allergies", allergies), ("Medications", medications), ("Conditions", conditions)]
            .filter { !clean($0.1).isEmpty }
        if items.isEmpty {
            Text("No allergies, medications or conditions listed.")
                .font(.system(size: 11)).foregroundStyle(pal.muted)
        } else {
            HStack(alignment: .top, spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    box(item.0, strong: true) { Text(clean(item.1)).font(.system(size: 11, weight: .medium)) }
                }
            }
        }
    }

    private func box<Content: View>(_ title: String, strong: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased()).font(.system(size: 9, weight: .bold)).tracking(0.8)
                .foregroundStyle(strong ? pal.alert : pal.muted)
            content()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(pal.tile, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(strong ? pal.alert.opacity(0.5) : .clear, lineWidth: 1))
    }
}

/// Colors for the shared pages: themed on screen, black on white for the PDF.
struct PagePalette {
    let screen: Bool
    var ink: Color { screen ? .primary : .black }
    var muted: Color { screen ? .secondary : .gray }
    var tile: Color { screen ? Color.white.opacity(0.07) : Color(white: 0.95) }
    /// For allergies and medications: stands out on screen and in print.
    var alert: Color { screen ? .lokiCoral : Color(red: 0.75, green: 0.2, blue: 0.15) }
}

private struct PageStyle: ViewModifier {
    let screen: Bool

    func body(content: Content) -> some View {
        if screen {
            content
                .foregroundStyle(.primary)
                .glassCard(radius: 20)
        } else {
            content
                .foregroundStyle(.black)
                .background(.white)
                .environment(\.colorScheme, .light)
        }
    }
}
