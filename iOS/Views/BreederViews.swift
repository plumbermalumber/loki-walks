import SwiftUI
import SwiftData

/// Breeder mode: link puppies to their mom and dad, keep litters grouped on the Dogs tab,
/// and send a puppy's card to its new owner. Off unless turned on in Settings.
enum Breeder {
    static let key = "breederMode"

    /// Dogs in the app that list this dog as a parent.
    static func puppies(of dog: Dog, in dogs: [Dog]) -> [Dog] {
        dogs.filter { $0.id != dog.id && $0.parentIDs.contains(dog.id) }
    }

    /// This dog's parents that are in the app.
    static func parents(of dog: Dog, in dogs: [Dog]) -> [Dog] {
        let ids = dog.parentIDs
        return dogs.filter { ids.contains($0.id) && $0.id != dog.id }
    }

    /// The parent a puppy is listed under on the Dogs tab: the first of its parents in the dog order.
    static func home(of dog: Dog, in ordered: [Dog]) -> Dog? {
        ordered.first { dog.parentIDs.contains($0.id) && $0.id != dog.id }
    }

    /// "Mom: Luna · Dad: Max · 6 puppies"
    static func summary(of dog: Dog, in dogs: [Dog]) -> String {
        var parts = parents(of: dog, in: dogs).map { parent in
            "\(parent.sex == "Female" ? "Mom" : parent.sex == "Male" ? "Dad" : "Parent"): \(parent.name)"
        }
        let pups = puppies(of: dog, in: dogs).count
        if pups > 0 { parts.append("\(pups) \(pups == 1 ? "puppy" : "puppies")") }
        return parts.isEmpty ? "Link parents and puppies" : parts.joined(separator: " · ")
    }

    static func ageText(_ birthday: Date?) -> String? {
        guard let months = Goals.ageInMonths(birthday: birthday) else { return nil }
        if let birthday, months < 3 {
            let weeks = max(0, Calendar.current.dateComponents([.weekOfYear], from: birthday, to: .now).weekOfYear ?? 0)
            return weeks == 1 ? "1 week" : "\(weeks) weeks"
        }
        switch months {
        case ..<12: return "\(months) months"
        case 12..<24: return "1 year"
        default: return "\(months / 12) years"
        }
    }
}

/// A smaller card for a puppy, tucked under its parent on the Dogs tab.
struct PuppyRow: View {
    let dog: Dog

    var body: some View {
        HStack(spacing: 12) {
            DogAvatar(dog: dog, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(dog.name).font(.headline)
                Text([dog.sex, Breeder.ageText(dog.birthday), dog.color].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(12)
        .glassCard(radius: 22)
        .accessibilityElement(children: .combine)
    }
}

/// The fold-out row under a parent: "6 puppies", tap to show or hide them.
struct LitterToggle: View {
    let count: Int
    let open: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "pawprint.fill").foregroundStyle(Color.lokiGold)
                Text("\(count) \(count == 1 ? "puppy" : "puppies")").font(.subheadline.weight(.bold))
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.subheadline.weight(.bold))
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .glassCard(radius: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(count) \(count == 1 ? "puppy" : "puppies")")
        .accessibilityValue(open ? "Shown" : "Hidden")
    }
}

/// In a dog's profile: pick its mom and dad, see its puppies, and send its card to a new owner.
struct FamilyCard: View {
    let dog: Dog
    @Query(sort: \Dog.createdAt) private var dogs: [Dog]
    @Query(sort: \Vaccine.given, order: .reverse) private var vaccines: [Vaccine]
    @State private var cardImage: UIImage?
    @State private var tick = 0

    private var others: [Dog] {
        let pups = Set(Breeder.puppies(of: dog, in: dogs).map(\.id))
        return dogs.filter { $0.id != dog.id && !pups.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Parents").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
            if others.isEmpty {
                Text("Add the mom and dad as dogs first, then pick them here.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(others) { other in
                let picked = dog.parentIDs.contains(other.id)
                Button { toggle(other) } label: {
                    HStack(spacing: 10) {
                        DogAvatar(dog: other, size: 34)
                        Text(other.name).foregroundStyle(Color.primary)
                        Spacer()
                        Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(picked ? Color.lokiMint : Color.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!picked && dog.parentIDs.count >= 2)
                .accessibilityAddTraits(picked ? .isSelected : [])
            }

            let pups = Breeder.puppies(of: dog, in: dogs)
            if !pups.isEmpty {
                Text("Puppies").font(.subheadline.weight(.bold)).foregroundStyle(.secondary).padding(.top, 4)
                Text(pups.map(\.name).joined(separator: ", ")).font(.body)
            }

            if let cardImage {
                ShareLink(item: Image(uiImage: cardImage),
                          subject: Text("\(dog.name)'s profile"),
                          message: Text(shareText),
                          preview: SharePreview("\(dog.name)'s profile", image: Image(uiImage: cardImage))) {
                    Label("Send to new owner", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(TintedButtonStyle(tint: .lokiGold))
                .padding(.top, 4)
            }
            Text("Sends a picture of \(dog.name)'s card by text, email or AirDrop. You pick who.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .task(id: tick) { render() }
    }

    private func toggle(_ other: Dog) {
        var ids = dog.parentIDs
        if let i = ids.firstIndex(of: other.id) { ids.remove(at: i) } else if ids.count < 2 { ids.append(other.id) }
        dog.parentIDs = ids
        DataController.shared.save()
        tick += 1
    }

    private var shareText: String {
        var lines = ["Meet \(dog.name)!"]
        let parents = Breeder.parents(of: dog, in: dogs)
        if !parents.isEmpty { lines.append("Parents: \(parents.map(\.name).joined(separator: " and ")).") }
        if let birthday = dog.birthday { lines.append("Born \(birthday.formatted(date: .long, time: .omitted)).") }
        lines.append("Sent from LOKI Walks.")
        return lines.joined(separator: " ")
    }

    @MainActor
    private func render() {
        let card = NewOwnerCard(dog: dog,
                                parents: Breeder.parents(of: dog, in: dogs),
                                shots: vaccines.filter { $0.dogID == dog.id })
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        cardImage = renderer.uiImage
    }
}

/// The picture a breeder sends: photo, name, the basics, parents, shots and feeding.
struct NewOwnerCard: View {
    let dog: Dog
    let parents: [Dog]
    let shots: [Vaccine]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                DogPortrait(dog: dog, width: 110)
                VStack(alignment: .leading, spacing: 4) {
                    Text(dog.name).font(.system(size: 32, weight: .heavy, design: .rounded))
                    if !dog.breed.isEmpty { Text(dog.breed).font(.title3.weight(.semibold)) }
                    Text([dog.sex, Breeder.ageText(dog.birthday), dog.color].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                if let birthday = dog.birthday { line("Born", birthday.formatted(date: .long, time: .omitted)) }
                if !parents.isEmpty {
                    line("Parents", parents.map { "\($0.name)\($0.breed.isEmpty ? "" : " (\($0.breed))")" }.joined(separator: " and "))
                }
                if dog.weightLb > 0 { line("Weight", Format.weight(dog.weightLb, metric: false)) }
                if !dog.microchip.isEmpty { line("Microchip", dog.microchip) }
                if !dog.feedingSummary.isEmpty { line("Feeding", dog.feedingSummary) }
                if !dog.allergies.isEmpty { line("Allergies", dog.allergies) }
                if !dog.medications.isEmpty { line("Medications", dog.medications) }
            }
            if !shots.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Shots").font(.headline)
                    ForEach(shots.prefix(8)) { shot in
                        Text("\(shot.name): \(shot.given.formatted(date: .abbreviated, time: .omitted))"
                             + (shot.due.map { ", next \($0.formatted(date: .abbreviated, time: .omitted))" } ?? ""))
                            .font(.subheadline)
                    }
                }
            }
            HStack(spacing: 6) {
                Image(systemName: "pawprint.fill")
                Text("LOKI Walks")
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(width: 390, alignment: .leading)
        .background(Color(red: 0.08, green: 0.08, blue: 0.11))
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }

    private func line(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label).font(.subheadline.weight(.bold)).foregroundStyle(Color.lokiGold).frame(width: 96, alignment: .leading)
            Text(value).font(.subheadline)
        }
    }
}
