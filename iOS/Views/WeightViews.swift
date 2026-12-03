import SwiftUI
import SwiftData
import Charts

/// The Today card: latest weight, the change, a small line over time, and every weigh-in folded underneath.
struct WeightCard: View {
    let dog: Dog
    @Query(sort: \WeightEntry.date, order: .reverse) private var all: [WeightEntry]
    @Environment(\.modelContext) private var context
    @AppStorage(Units.key) private var metric = false
    @State private var showingAll = false
    @State private var adding = false

    private var entries: [WeightEntry] { all.filter { $0.dogID == dog.id } }

    private func show(_ pounds: Double) -> String {
        metric ? String(format: "%.1f kg", pounds * 0.453592) : String(format: "%.1f lb", pounds)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "scalemass.fill").accessibilityHidden(true)
                Text("Weight").font(.subheadline.weight(.bold))
                Spacer(minLength: 0)
                Button { adding = true } label: {
                    Image(systemName: "plus").font(.subheadline.weight(.bold))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
                .glassOrb()
                .accessibilityLabel("Log a weight")
            }
            .foregroundStyle(Color.lokiGold)

            if let latest = entries.first {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(show(latest.pounds)).font(.system(size: 34, weight: .heavy, design: .rounded))
                    if let previous = entries.dropFirst().first {
                        let diff = latest.pounds - previous.pounds
                        Label(abs(diff) < 0.05 ? "Steady" : "\(diff > 0 ? "+" : "−")\(show(abs(diff)))",
                              systemImage: abs(diff) < 0.05 ? "equal" : (diff > 0 ? "arrow.up.right" : "arrow.down.right"))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Text(latest.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                }
                if entries.count > 1 { chart }
            } else {
                Text("No weigh-ins yet. Tap + to add \(dog.name)'s weight.").font(.subheadline).foregroundStyle(.secondary)
            }

            if entries.count > 1 {
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showingAll.toggle() }
                } label: {
                    HStack {
                        Text(showingAll ? "Hide weigh-ins" : "All \(entries.count) weigh-ins").font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.down").rotationEffect(.degrees(showingAll ? 180 : 0))
                    }
                    .foregroundStyle(.primary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showingAll {
                    VStack(spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            SwipeDeleteRow {
                                context.delete(entry)
                                try? context.save()
                            } content: {
                                HStack {
                                    Text(entry.date.formatted(date: .abbreviated, time: .omitted)).font(.subheadline)
                                    Spacer()
                                    if index + 1 < entries.count {
                                        let diff = entry.pounds - entries[index + 1].pounds
                                        if abs(diff) >= 0.05 {
                                            Text("\(diff > 0 ? "+" : "−")\(show(abs(diff)))").font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Text(show(entry.pounds)).font(.subheadline.weight(.bold)).monospacedDigit()
                                }
                                .padding(.vertical, 9)
                                .background(Color.black.opacity(0.001))
                            }
                            if index < entries.count - 1 { Divider().opacity(0.3) }
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .padding(16)
        .glassCard(radius: 24)
        .sheet(isPresented: $adding) {
            NavigationStack { WeightAddView(dog: dog, last: entries.first?.pounds ?? dog.weightLb) }
                .presentationDetents([.medium])
        }
    }

    private var chart: some View {
        let points = Array(entries.prefix(24).reversed())
        let values = points.map(\.pounds)
        let low = (values.min() ?? 0) - 1, high = (values.max() ?? 0) + 1
        return Chart(points) { entry in
            AreaMark(x: .value("Date", entry.date), yStart: .value("Base", low), yEnd: .value("Weight", entry.pounds))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(LinearGradient(colors: [Color.lokiGold.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("Date", entry.date), y: .value("Weight", entry.pounds))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(Color.lokiGold)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
            PointMark(x: .value("Date", entry.date), y: .value("Weight", entry.pounds))
                .foregroundStyle(Color.lokiGold)
                .symbolSize(28)
        }
        .chartYScale(domain: low...high)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .frame(height: 90)
        .accessibilityLabel("Weight over time")
        .accessibilityValue(points.map { "\($0.date.formatted(date: .abbreviated, time: .omitted)) \(show($0.pounds))" }.joined(separator: ", "))
    }
}

/// Log a weigh-in, in pounds or kilograms (whichever Settings uses).
struct WeightAddView: View {
    let dog: Dog
    let last: Double
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Units.key) private var metric = false
    @State private var value = 0.0
    @State private var date = Date()

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField("Weight", value: $value, format: .number.precision(.fractionLength(0...1)))
                        .keyboardType(.decimalPad)
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                    Text(metric ? "kg" : "lb").font(.title2.weight(.bold)).foregroundStyle(.secondary)
                }
                Stepper("Adjust", value: $value, in: 0...400, step: metric ? 0.1 : 0.2)
                DatePicker("When", selection: $date, in: ...Date(), displayedComponents: .date)
            } footer: {
                Text("Also updates \(dog.name)'s weight on the profile.")
            }
            .glassRows()
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiGold, .lokiButter, .clear]))
        .navigationTitle("\(dog.name)'s weight")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    let pounds = metric ? value / 0.453592 : value
                    DataController.shared.logWeight(pounds, dogID: dog.id, date: date)
                    dismiss()
                }
                .fontWeight(.bold)
                .disabled(value <= 0)
            }
        }
        .onAppear { value = ((metric ? last * 0.453592 : last) * 10).rounded() / 10 }
    }
}
