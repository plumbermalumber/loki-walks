import Foundation
import SwiftData

/// A made-up dog with two weeks of history, for trying LOKI out: walks with more than one dog,
/// the Daily challenge, the Dogs card. Everything it adds belongs only to the sample dog, so
/// removing it takes all of that away and leaves your own dogs exactly as they were.
@MainActor
enum SampleDog {
    static let key = "sample.dogIDs"

    static var ids: [UUID] {
        (UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(UUID.init(uuidString:))
    }

    static func current() -> Dog? {
        let list = ids
        return DataController.shared.dogs().first { list.contains($0.id) }
    }

    @discardableResult
    static func add() -> Dog {
        let data = DataController.shared
        let context = data.context
        let taken = Set(data.dogs().map { $0.name.lowercased() })
        let name = ["Benny", "Mochi", "Pickles", "Waffles", "Juniper", "Biscuit", "Ziggy", "Olive", "Tater", "Noodle"]
            .filter { !taken.contains($0.lowercased()) }.randomElement() ?? "Sample Pup"
        let breeds: [(String, DogSize, ClosedRange<Double>)] = [
            ("Corgi", .small, 24...30), ("Beagle", .small, 20...28), ("Labrador Retriever", .large, 60...78),
            ("Border Collie", .medium, 32...45), ("Golden Retriever", .large, 58...72), ("Mixed breed", .medium, 30...55),
            ("French Bulldog", .small, 18...26), ("Australian Shepherd", .medium, 40...58)
        ]
        let breed = breeds.randomElement()!
        let cal = Calendar.current
        let now = Date()
        let years = Int.random(in: 1...9)
        let birthday = cal.date(byAdding: .day, value: -(years * 365 + Int.random(in: 10...330)), to: now)
        let weight = (Double.random(in: breed.2) * 10).rounded() / 10

        let dog = Dog(name: name, breed: breed.0, size: breed.1, weightLb: weight, birthday: birthday)
        dog.sex = Bool.random() ? "Male" : "Female"
        dog.neutered = true
        dog.vetName = "Maple Street Animal Clinic"
        dog.nextVetVisit = cal.date(bySettingHour: [9, 10, 14, 15].randomElement()!, minute: [0, 30].randomElement()!, second: 0,
                                    of: cal.date(byAdding: .day, value: Int.random(in: 6...40), to: now) ?? now)
        dog.mealsPerDay = 2
        dog.mealAmount = breed.1 == .small ? 1 : 2
        dog.mealUnit = "cup"
        dog.foodName = ["Salmon and rice", "Chicken and oats", "Lamb and barley"].randomElement()!
        context.insert(dog)
        let id = dog.id

        // Two weeks of days: morning and evening walks, some play, the odd jog, and potty breaks.
        for daysAgo in 0..<14 {
            guard let day = cal.date(byAdding: .day, value: -daysAgo, to: cal.startOfDay(for: now)) else { continue }
            func at(_ hour: Int, _ minute: Int) -> Date {
                cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
            }
            var outings: [ActivityRecord] = []
            let morning = at(Int.random(in: 6...8), Int.random(in: 0...59))
            outings.append(walk(id, .walk, morning, minutes: Double.random(in: 18...35)))
            let evening = at(Int.random(in: 17...19), Int.random(in: 0...59))
            outings.append(walk(id, daysAgo % 3 == 1 ? .jog : .walk, evening, minutes: Double.random(in: 22...45)))
            if Bool.random() {
                outings.append(walk(id, .play, at(Int.random(in: 12...15), Int.random(in: 0...59)), minutes: Double.random(in: 8...20)))
            }
            for outing in outings where outing.end <= now {
                context.insert(Activity(record: outing))
            }
            // Pees on most outings, a poop on the morning walk and often the evening one.
            var breaks: [(BathroomType, Date)] = [
                (.pee, morning.addingTimeInterval(Double.random(in: 120...600))),
                (.poop, morning.addingTimeInterval(Double.random(in: 600...1200))),
                (.pee, evening.addingTimeInterval(Double.random(in: 120...600))),
                (.pee, at(Int.random(in: 21...22), Int.random(in: 0...59)))
            ]
            if Int.random(in: 0..<3) > 0 { breaks.append((.poop, evening.addingTimeInterval(Double.random(in: 700...1500)))) }
            for (type, time) in breaks where time <= now {
                context.insert(Activity(record: ActivityRecord(dogIDs: [id], kind: .bathroom, start: time, end: time,
                                                               activeSeconds: 0, bathroom: type, source: .manual)))
            }
            if daysAgo < 10, let moodTime = cal.date(byAdding: .hour, value: 1, to: evening), moodTime <= now {
                let mood = [DogMood.happy, .happy, .playful, .calm, .tired, .calm, .grumpy].randomElement()!
                context.insert(MoodEntry(dogID: id, mood: mood, date: moodTime))
            }
        }

        // Shots, all with dates still ahead, so no overdue alerts.
        let shots: [(String, Int, Int)] = [("Rabies", -330, 35), ("DHPP", -500, 230), ("Bordetella", -150, 30 + Int.random(in: 0...60))]
        for shot in shots {
            let given = cal.date(byAdding: .day, value: shot.1, to: now) ?? now
            let due = cal.date(byAdding: .day, value: shot.2, to: now)
            context.insert(Vaccine(dogID: id, name: shot.0, given: given, due: due))
        }
        // A few weigh-ins.
        for (index, daysAgo) in [90, 60, 30, 3].enumerated() {
            let date = cal.date(byAdding: .day, value: -daysAgo, to: now) ?? now
            context.insert(WeightEntry(dogID: id, pounds: weight - 1.2 + Double(index) * 0.4, date: date))
        }
        context.insert(VetRecord(dogID: id, date: cal.date(byAdding: .day, value: -62, to: now) ?? now,
                                 title: "Annual checkup",
                                 notes: "Healthy weight. Teeth look good. Keep up the daily walks.", image: nil))

        UserDefaults.standard.set((ids + [id]).map(\.uuidString), forKey: key)
        data.save()
        PhoneSync.shared.pushSnapshot()
        WidgetWriter.refresh()
        return dog
    }

    /// Removes the sample dog and everything that belongs only to it.
    static func removeAll() {
        let data = DataController.shared
        let context = data.context
        let list = ids
        guard !list.isEmpty else { return }
        for dog in data.dogs() where list.contains(dog.id) { context.delete(dog) }
        for activity in (try? context.fetch(FetchDescriptor<Activity>())) ?? [] {
            let left = activity.dogIDs.filter { !list.contains($0) }
            if left.isEmpty { context.delete(activity) } else if left.count != activity.dogIDs.count { activity.dogIDs = left }
        }
        for shot in (try? context.fetch(FetchDescriptor<Vaccine>())) ?? [] where list.contains(shot.dogID) { context.delete(shot) }
        for entry in (try? context.fetch(FetchDescriptor<WeightEntry>())) ?? [] where list.contains(entry.dogID) { context.delete(entry) }
        for mood in (try? context.fetch(FetchDescriptor<MoodEntry>())) ?? [] where list.contains(mood.dogID) { context.delete(mood) }
        for record in (try? context.fetch(FetchDescriptor<VetRecord>())) ?? [] where list.contains(record.dogID) { context.delete(record) }
        ChallengeHistory.remove(dogIDs: list)
        UserDefaults.standard.removeObject(forKey: key)
        data.save()
        PhoneSync.shared.pushSnapshot()
        WidgetWriter.refresh()
    }

    private static func walk(_ id: UUID, _ kind: ActivityKind, _ start: Date, minutes: Double) -> ActivityRecord {
        let seconds = minutes * 60
        let meters: Double
        switch kind {
        case .walk: meters = seconds * Double.random(in: 1.1...1.4)
        case .jog: meters = seconds * Double.random(in: 2.2...2.8)
        default: meters = 0
        }
        return ActivityRecord(dogIDs: [id], kind: kind, start: start, end: start.addingTimeInterval(seconds),
                              activeSeconds: seconds, distanceMeters: meters, source: .manual)
    }
}
