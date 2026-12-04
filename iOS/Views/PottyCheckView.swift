import SwiftUI
import SwiftData

/// "Any pee or poop on that walk?" Asked once per walk or jog that ended with none logged.
enum PottyCheck {
    private static let handledKey = "pottyCheck.handled"

    static func handled() -> Set<String> {
        Set((UserDefaults.standard.string(forKey: handledKey) ?? "").split(separator: ",").map(String.init))
    }

    static func markHandled(_ id: String) {
        // Only the latest few are kept; older walks are never asked about anyway.
        let list = Array(handled().union([id]).suffix(40))
        UserDefaults.standard.set(list.joined(separator: ","), forKey: handledKey)
    }

    /// Pees and poops for these dogs from a little before the walk to a little after it.
    static func bathrooms(during record: ActivityRecord, in records: [ActivityRecord]) -> [ActivityRecord] {
        let from = record.start.addingTimeInterval(-120), to = record.end.addingTimeInterval(600)
        return records.filter { $0.kind == .bathroom && $0.end >= from && $0.end <= to
            && !Set($0.dogIDs).isDisjoint(with: record.dogIDs) }
    }

    /// Walks and jogs of 5+ minutes that ended in the last 8 hours, with nothing logged and not asked yet.
    static func needsAsking(_ record: ActivityRecord, in records: [ActivityRecord]) -> Bool {
        guard record.kind == .walk || record.kind == .jog, record.activeSeconds >= 120,
              // The watch asks on its own wrist right after a watch walk.
              record.source != .watch,
              record.end > Date().addingTimeInterval(-8 * 3600),
              !handled().contains(record.id.uuidString) else { return false }
        return bathrooms(during: record, in: records).isEmpty
    }

    static func next(in records: [ActivityRecord]) -> ActivityRecord? {
        records.filter { needsAsking($0, in: records) }.max { $0.end < $1.end }
    }
}

/// The popup: when and how long, then big Pee, Poop, Both and Neither buttons.
struct PottyCheckView: View {
    let record: ActivityRecord
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Environment(\.dismiss) private var dismiss
    @State private var done = false

    private var names: String {
        let n = dogs.filter { record.dogIDs.contains($0.id) }.map(\.name)
        return n.isEmpty ? "your dog" : n.joined(separator: " & ")
    }

    var body: some View {
        VStack(spacing: 18) {
            Capsule().fill(.white.opacity(0.25)).frame(width: 40, height: 5).padding(.top, 8)
            Image(systemName: record.kind.symbol)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(record.kind.color)
                .frame(width: 76, height: 76)
                .background(record.kind.color.opacity(0.16), in: Circle())
            VStack(spacing: 6) {
                Text("Any pee or poop?").font(.title.weight(.heavy))
                Text("\(record.minutes) min \(record.kind.title.lowercased()) with \(names)")
                    .font(.headline)
                Text(record.end.formatted(.dateTime.weekday(.wide).month().day().hour().minute()))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                answer("Pee", symbol: "drop.fill") { log([.pee]) }
                answer("Poop", poop: true) { log([.poop]) }
                answer("Both", symbol: "checkmark.circle.fill") { log([.pee, .poop]) }
            }
            Button {
                close()
            } label: {
                Text("Neither, all good").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
            }
            .buttonStyle(.plain)
            .glassCard(radius: 18)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .sensoryFeedback(.success, trigger: done)
        .presentationDetents([.height(470)])
        .presentationBackground(.ultraThinMaterial)
        .onDisappear { PottyCheck.markHandled(record.id.uuidString) }
    }

    private func answer(_ title: String, symbol: String = "", poop: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Group {
                    if poop { PoopShape().fill(Color.lokiLilac).frame(width: 30, height: 27) }
                    else { Image(systemName: symbol).font(.system(size: 28, weight: .semibold)).foregroundStyle(Color.lokiLilac) }
                }
                .frame(height: 32)
                Text(title).font(.headline)
            }
            .frame(maxWidth: .infinity, minHeight: 100)
            .glassCard(radius: 22)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(title.lowercased())")
    }

    private func log(_ types: [BathroomType]) {
        let at = record.end.addingTimeInterval(-60)
        for type in types { DataController.shared.logBathroom(type, dogIDs: record.dogIDs, at: at) }
        done = true
        close()
    }

    private func close() {
        PottyCheck.markHandled(record.id.uuidString)
        Reminders.cancelPottyQuestions()
        dismiss()
    }
}
