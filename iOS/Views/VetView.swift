import SwiftUI
import SwiftData
import Charts

struct VetView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Query private var activities: [Activity]
    @AppStorage(Selection.key) private var selectedID = ""

    @State private var days = 30
    @State private var includeProfile = true
    @State private var includeActivity = true
    @State private var includeBathroom = true
    @State private var includeWeight = true
    @State private var includeHealth = true
    @State private var audience: ShareAudience = .vet
    @State private var pdfURL: URL?
    @AppStorage(Units.key) private var metric = false

    private var dog: Dog? { currentDog(dogs, selectedID: selectedID) }

    var body: some View {
        NavigationStack {
            ZStack {
                GlowBackground(colors: [.lokiLilac, .lokiSky, .lokiMint])
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Picker("Who it's for", selection: $audience) {
                            ForEach(ShareAudience.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        if audience == .sitter, let dog, !dog.isVisiting {
                            // Sitter has LOKI: lend the dog. No LOKI: the care sheet PDF below.
                            LendToSitterCard(dog: dog)
                            Text("No LOKI? Send a care sheet instead")
                                .font(.headline).padding(.top, 6)
                        }
                        Picker("Range", selection: $days) {
                            Text("7 days").tag(7)
                            Text("30 days").tag(30)
                            Text("90 days").tag(90)
                            Text("1 year").tag(365)
                        }
                        .pickerStyle(.segmented)

                        VStack(spacing: 0) {
                            Toggle("Health profile and vaccines", isOn: $includeHealth).padding(.vertical, 8)
                            Divider().overlay(.white.opacity(0.08))
                            Toggle("Dog profile", isOn: $includeProfile).padding(.vertical, 8)
                            Divider().overlay(.white.opacity(0.08))
                            Toggle("Walks, jogs and play", isOn: $includeActivity).padding(.vertical, 8)
                            Divider().overlay(.white.opacity(0.08))
                            Toggle("Bathroom log", isOn: $includeBathroom).padding(.vertical, 8)
                            Divider().overlay(.white.opacity(0.08))
                            Toggle("Weight history", isOn: $includeWeight).padding(.vertical, 8)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 4)
                        .glassCard()

                        if let dog {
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
                            Text("The PDF is made on this iPhone. You choose where it goes: Mail, Messages, AirDrop or Files.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Share")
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

    private var settingsKey: String {
        "\(dog?.id.uuidString ?? "")-\(days)-\(includeProfile)-\(includeActivity)-\(includeBathroom)-\(includeWeight)-\(includeHealth)-\(audience.rawValue)-\(metric)-\(activities.count)"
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
            medications: dog.medications, behavior: dog.behavior, diet: dog.diet,
            vetName: dog.vetName, vetPhone: dog.vetPhone,
            vaccines: DataController.shared.vaccines(for: dog.id).map { (name: $0.name, given: $0.given, due: $0.due) },
            metric: metric,
            audience: audience,
            routine: routine(for: dog),
            screen: screen)
    }

    /// Builds a PDF: page 1 is the health profile (if included), then the activity report.
    @MainActor
    private func makePDF() {
        guard let dog else { pdfURL = nil; return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(dog.name) \(audience == .vet ? "vet report" : "care sheet").pdf")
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

        if includeHealth { addPage(healthPage(dog)) }
        addPage(report(dog))
        pdf.closePDF()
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
    let vaccines: [(name: String, given: Date, due: Date?)]
    let metric: Bool
    var audience: ShareAudience = .vet
    /// Plain-language daily routine, for sitters.
    var routine: [String] = []
    /// true: the on-screen preview, styled like the rest of the app. false: the white printable page.
    var screen = false
    private var pal: PagePalette { PagePalette(screen: screen) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                if let photo, let image = UIImage(data: photo) {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: 72, height: 72).clipShape(Circle())
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.system(size: 24, weight: .heavy))
                    Text(audience == .vet ? "Health profile" : "Care sheet").font(.system(size: 12)).foregroundStyle(pal.muted)
                }
                Spacer()
                Text(Date.now.formatted(date: .abbreviated, time: .omitted)).font(.system(size: 11))
            }
            Rectangle().fill(pal.ink).frame(height: 2)

            section("About") {
                row("Breed", breed)
                row("Size", size.title)
                row("Color", color)
                row("Sex", sex.isEmpty ? "" : sex + (neutered ? ", spayed/neutered" : ""))
                row("Age", age)
                row("Weight", Format.weight(weightLb, metric: metric))
                row("Microchip", microchip)
            }
            if audience == .sitter && !routine.isEmpty {
                section("Daily routine") {
                    ForEach(routine, id: \.self) { line in
                        Text(line).font(.system(size: 11))
                    }
                }
            }
            section("Health") {
                row("Known conditions", conditions)
                row("Allergies", allergies)
                row("Medications", medications)
                row("Behavior", behavior)
                row("Diet", diet)
            }
            if !vaccines.isEmpty {
                section("Vaccines") {
                    ForEach(Array(vaccines.enumerated()), id: \.offset) { _, shot in
                        HStack {
                            Text(shot.name).font(.system(size: 11, weight: .semibold))
                            Spacer()
                            Text("Given \(shot.given.formatted(date: .abbreviated, time: .omitted))").font(.system(size: 10))
                            if let due = shot.due {
                                Text(due < .now ? "OVERDUE" : "Due \(due.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.system(size: 10, weight: due < .now ? .bold : .regular))
                                    .frame(width: 110, alignment: .trailing)
                            }
                        }
                    }
                }
            }
            if !vetName.isEmpty || !vetPhone.isEmpty {
                section("Vet") {
                    row("Clinic", vetName)
                    row("Phone", vetPhone)
                }
            }
            Text("Provided by the owner. Not a medical record.")
                .font(.system(size: 9)).foregroundStyle(pal.muted).padding(.top, 6)
        }
        .padding(screen ? 20 : 32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PageStyle(screen: screen))
    }

    private var age: String {
        guard let months = Goals.ageInMonths(birthday: birthday) else { return "" }
        let born = birthday.map { " (born \($0.formatted(date: .abbreviated, time: .omitted)))" } ?? ""
        return (months < 12 ? "\(months) months" : "\(months / 12) years") + born
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 13, weight: .bold))
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(pal.tile, in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private func row(_ label: String, _ value: String) -> some View {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        HStack(alignment: .top) {
            Text(label).font(.system(size: 10)).foregroundStyle(pal.muted).frame(width: 110, alignment: .leading)
            Text(trimmed.isEmpty ? "Not provided" : trimmed)
                .font(.system(size: 11))
                .foregroundStyle(trimmed.isEmpty ? pal.muted : pal.ink)
        }
    }
}

/// Colors for the shared pages: themed on screen, black on white for the PDF.
struct PagePalette {
    let screen: Bool
    var ink: Color { screen ? .primary : .black }
    var muted: Color { screen ? .secondary : .gray }
    var tile: Color { screen ? Color.white.opacity(0.07) : Color(white: 0.95) }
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
