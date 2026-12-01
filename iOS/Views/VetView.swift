import SwiftUI
import SwiftData

struct VetView: View {
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Query private var activities: [Activity]
    @AppStorage(Selection.key) private var selectedID = ""

    @State private var days = 30
    @State private var includeProfile = true
    @State private var includeActivity = true
    @State private var includeBathroom = true
    @State private var includeWeight = true
    @State private var pdfURL: URL?
    @AppStorage(Units.key) private var metric = false

    private var dog: Dog? { currentDog(dogs, selectedID: selectedID) }

    var body: some View {
        NavigationStack {
            ZStack {
                GlowBackground(colors: [.lokiLilac, .lokiSky, .lokiMint])
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Everything they'll ask. Minus the sock incident.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Picker("Range", selection: $days) {
                            Text("7 days").tag(7)
                            Text("30 days").tag(30)
                            Text("90 days").tag(90)
                        }
                        .pickerStyle(.segmented)

                        VStack(spacing: 0) {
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
                            report(dog)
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
            .navigationTitle("For the vet")
            .task(id: settingsKey) { makePDF() }
        }
    }

    private var settingsKey: String {
        "\(dog?.id.uuidString ?? "")-\(days)-\(includeProfile)-\(includeActivity)-\(includeBathroom)-\(includeWeight)-\(metric)-\(activities.count)"
    }

    private func report(_ dog: Dog) -> VetReport {
        let since = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: .now)) ?? .now
        let records = activities.filter { $0.dogIDs.contains(dog.id) && $0.start >= since }.map(\.record)
        return VetReport(
            name: dog.name, breed: dog.breed, size: dog.size, weightLb: dog.weightLb,
            birthday: dog.birthday, goal: dog.goalMinutes, since: since, days: days, records: records,
            includeProfile: includeProfile, includeActivity: includeActivity, includeBathroom: includeBathroom,
            includeWeight: includeWeight, weights: DataController.shared.weights(for: dog.id).map { (date: $0.date, pounds: $0.pounds) },
            metric: metric)
    }

    @MainActor
    private func makePDF() {
        guard let dog else { pdfURL = nil; return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(dog.name) activity report.pdf")
        let renderer = ImageRenderer(content: report(dog).frame(width: 612))
        renderer.render { size, draw in
            var box = CGRect(x: 0, y: 0, width: 612, height: max(792, size.height))
            guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            pdf.beginPDFPage(nil)
            draw(pdf)
            pdf.endPDFPage()
            pdf.closePDF()
        }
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
            Rectangle().fill(.black).frame(height: 2)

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
                Text("Weight").font(.system(size: 13, weight: .bold)).padding(.top, 4)
                Text(weightLine(first: first.pounds, last: last.pounds, since: first.date))
                    .font(.system(size: 11))
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(weights.suffix(8).enumerated()), id: \.offset) { _, w in
                        Text("\(w.date.formatted(date: .abbreviated, time: .omitted))  \(Format.weight(w.pounds, metric: metric))")
                            .font(.system(size: 10, design: .monospaced))
                    }
                }
            }

            if includeActivity || includeBathroom {
                Text("Log").font(.system(size: 13, weight: .bold)).padding(.top, 4)
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(logLines.prefix(40), id: \.self) { line in
                        Text(line).font(.system(size: 10, design: .monospaced))
                    }
                    if logLines.count > 40 {
                        Text("Plus \(logLines.count - 40) more entries.").font(.system(size: 10))
                    }
                }
            }

            Text("Tracked with LOKI on Apple Watch and iPhone. Distances come from GPS on the owner's Apple Watch or iPhone. Goals are general guidance, not veterinary advice.")
                .font(.system(size: 9)).foregroundStyle(.gray).padding(.top, 6)
        }
        .padding(32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.black)
        .background(.white)
        .environment(\.colorScheme, .light)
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

    private var logLines: [String] {
        records
            .filter { ($0.kind.isTimed && includeActivity) || ($0.kind == .bathroom && includeBathroom) }
            .sorted { $0.start > $1.start }
            .map { r in
                let when = r.start.formatted(.dateTime.month(.abbreviated).day().hour().minute())
                if r.kind == .bathroom { return "\(when)  Bathroom  \(r.bathroom?.title ?? "")" }
                let dist = r.kind.tracksDistance ? "  " + Format.distance(r.distanceMeters, metric: metric) : ""
                return "\(when)  \(r.kind.title)  \(r.minutes) min\(dist)"
            }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 17, weight: .heavy))
            Text(label).font(.system(size: 10)).foregroundStyle(.gray)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(white: 0.95), in: RoundedRectangle(cornerRadius: 10))
    }
}
