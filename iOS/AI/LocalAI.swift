import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Optional AI helpers. Off until the person turns them on.
/// Everything runs on this iPhone with Apple's on-device model (Apple Intelligence).
/// Nothing is sent to LOKI, to Apple's servers, or to anyone else, and LOKI never
/// saves anything the AI suggests until the person checks it and taps Use.
enum LocalAI {
    /// The kill switch, in Settings.
    static let enabledKey = "ai.enabled"
    /// Set once the first-launch question has been answered.
    static let askedKey = "ai.asked"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    /// True when this iPhone can run the on-device model right now.
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    /// Enabled in Settings and able to run.
    static var isReady: Bool { isEnabled && isAvailable }

    /// Plain-language status for Settings.
    static var statusText: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return "Ready on this iPhone."
            case .unavailable(.appleIntelligenceNotEnabled):
                return "Turn on Apple Intelligence in the Settings app to use this."
            case .unavailable(.modelNotReady):
                return "Apple Intelligence is still getting ready. Try again in a little while."
            case .unavailable(.deviceNotEligible):
                return "This iPhone can't run Apple Intelligence, so these stay off."
            default:
                return "Not available on this iPhone right now."
            }
        }
        #endif
        return "Needs iOS 26 or later with Apple Intelligence."
    }

    enum Failure: LocalizedError {
        case unavailable
        var errorDescription: String? { "On-device AI isn't available right now. \(LocalAI.statusText)" }
    }

    /// Reads pasted or typed notes ("Biscuit, 4yo lab, 62 lbs, allergic to chicken, vet is Dr Kim 555-0100")
    /// and picks out profile fields. Only fills what the notes actually say.
    static func readNotes(_ notes: String) async throws -> DogDraft {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            let session = LanguageModelSession(instructions: """
                You read notes a dog owner wrote and copy facts about the dog into fields.
                Only use facts that are written in the notes. Never guess or invent anything.
                Leave a field as an empty string, or 0 for numbers, when the notes don't say.
                Keep the owner's wording for health notes, just shorter. Today is \(Date.now.formatted(date: .long, time: .omitted)).
                """)
            let response = try await session.respond(to: "Notes:\n\(notes)", generating: ProfileFields.self)
            return response.content.draft
        }
        #endif
        throw Failure.unavailable
    }

    /// Tidies the free-text health notes: fixes typos, removes repeats, keeps every fact.
    static func tidy(_ draft: DogDraft) async throws -> DogDraft {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            let session = LanguageModelSession(instructions: """
                You tidy a dog's health notes for a vet or a pet sitter.
                Fix spelling, remove repeats and write short clear phrases.
                Keep every fact, dose and number exactly. Never add new facts or medical advice.
                Leave a field as an empty string if it was empty.
                """)
            let prompt = """
                Conditions: \(draft.conditions)
                Allergies: \(draft.allergies)
                Medications: \(draft.medications)
                Behavior: \(draft.behavior)
                Diet: \(draft.diet)
                """
            let response = try await session.respond(to: prompt, generating: HealthNotes.self)
            var out = DogDraft()
            out.conditions = response.content.conditions
            out.allergies = response.content.allergies
            out.medications = response.content.medications
            out.behavior = response.content.behavior
            out.diet = response.content.diet
            return out
        }
        #endif
        throw Failure.unavailable
    }

    /// Two or three plain sentences about a dog's recent history, for anyone who'd rather
    /// read or hear a summary than read a chart (great with VoiceOver).
    static func summarize(facts: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            let session = LanguageModelSession(instructions: """
                You explain a dog's activity numbers in two or three short, friendly, plain sentences.
                Use only the numbers given. Don't give medical advice. No lists, no emoji.
                """)
            let response = try await session.respond(to: facts)
            return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        #endif
        throw Failure.unavailable
    }
}

/// What the AI suggests for a dog's profile. Empty or zero means "not mentioned".
struct DogDraft: Equatable {
    var name = ""
    var breed = ""
    var color = ""
    var sex = ""
    /// "yes", "no", or "" if not mentioned.
    var neutered = ""
    var weightPounds = 0.0
    var birthday: Date?
    var microchip = ""
    var conditions = ""
    var allergies = ""
    var medications = ""
    var behavior = ""
    var diet = ""
    var vetName = ""
    var vetPhone = ""
    var emergencyVetName = ""
    var emergencyVetPhone = ""
    var backupName = ""
    var backupPhone = ""

    struct Field: Identifiable {
        let key: String
        let label: String
        let value: String
        var id: String { key }
    }

    /// Each suggestion with a label, for the review list. Empty ones are left out.
    var fields: [Field] {
        var out: [Field] = []
        func add(_ key: String, _ label: String, _ value: String) {
            let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty { out.append(Field(key: key, label: label, value: v)) }
        }
        add("name", "Name", name)
        add("breed", "Breed", breed)
        add("color", "Color", color)
        add("sex", "Sex", sex)
        add("neutered", "Spayed or neutered", neutered == "yes" ? "Yes" : (neutered == "no" ? "No" : ""))
        add("weight", "Weight", weightPounds > 0 ? String(format: "%.0f lb", weightPounds) : "")
        add("birthday", "Birthday", birthday?.formatted(date: .abbreviated, time: .omitted) ?? "")
        add("microchip", "Microchip", microchip)
        add("conditions", "Conditions", conditions)
        add("allergies", "Allergies", allergies)
        add("medications", "Medications", medications)
        add("behavior", "Behavior", behavior)
        add("diet", "Diet", diet)
        add("vetName", "Vet", vetName)
        add("vetPhone", "Vet phone", vetPhone)
        add("emergencyVetName", "Emergency vet", emergencyVetName)
        add("emergencyVetPhone", "Emergency vet phone", emergencyVetPhone)
        add("backupName", "Backup person", backupName)
        add("backupPhone", "Backup phone", backupPhone)
        return out
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct ProfileFields {
    @Guide(description: "The dog's name")
    var name: String
    @Guide(description: "Breed or mix, like Labrador or Beagle mix")
    var breed: String
    @Guide(description: "Coat color")
    var color: String
    @Guide(description: "Male, Female, or empty")
    var sex: String
    @Guide(description: "yes if spayed or neutered, no if intact, empty if not mentioned")
    var neutered: String
    @Guide(description: "Weight in pounds. Convert kilograms to pounds. 0 if not mentioned")
    var weightPounds: Double
    @Guide(description: "Birthday as YYYY-MM-DD. If only an age is given, work out the year and use January 1. Empty if not mentioned")
    var birthday: String
    @Guide(description: "Microchip number")
    var microchip: String
    @Guide(description: "Known health conditions or illnesses")
    var conditions: String
    @Guide(description: "Allergies")
    var allergies: String
    @Guide(description: "Medications with dose and how often")
    var medications: String
    @Guide(description: "Behavior notes, fears, quirks")
    var behavior: String
    @Guide(description: "Food, amounts and treats")
    var diet: String
    @Guide(description: "Regular vet or clinic name")
    var vetName: String
    @Guide(description: "Regular vet phone number")
    var vetPhone: String
    @Guide(description: "Emergency or 24-hour vet name")
    var emergencyVetName: String
    @Guide(description: "Emergency vet phone number")
    var emergencyVetPhone: String
    @Guide(description: "A backup person to call, like a neighbor or family member")
    var backupName: String
    @Guide(description: "The backup person's phone number")
    var backupPhone: String

    var draft: DogDraft {
        var d = DogDraft()
        d.name = name; d.breed = breed; d.color = color
        let s = sex.lowercased()
        d.sex = s.hasPrefix("f") ? "Female" : (s.hasPrefix("m") ? "Male" : "")
        let n = neutered.lowercased()
        d.neutered = n.hasPrefix("y") ? "yes" : (n.hasPrefix("n") ? "no" : "")
        d.weightPounds = (1...250).contains(weightPounds) ? weightPounds : 0
        let parser = DateFormatter()
        parser.dateFormat = "yyyy-MM-dd"
        parser.locale = Locale(identifier: "en_US_POSIX")
        if let date = parser.date(from: birthday), date <= .now { d.birthday = date }
        d.microchip = microchip; d.conditions = conditions; d.allergies = allergies
        d.medications = medications; d.behavior = behavior; d.diet = diet
        d.vetName = vetName; d.vetPhone = vetPhone
        d.emergencyVetName = emergencyVetName; d.emergencyVetPhone = emergencyVetPhone
        d.backupName = backupName; d.backupPhone = backupPhone
        return d
    }
}

@available(iOS 26.0, *)
@Generable
struct HealthNotes {
    @Guide(description: "Tidied known conditions")
    var conditions: String
    @Guide(description: "Tidied allergies")
    var allergies: String
    @Guide(description: "Tidied medications, keeping doses exactly")
    var medications: String
    @Guide(description: "Tidied behavior notes")
    var behavior: String
    @Guide(description: "Tidied diet notes")
    var diet: String
}
#endif
