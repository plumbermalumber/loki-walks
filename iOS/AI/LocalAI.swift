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
                If the notes mention a vaccine or shot, like rabies, DHPP, distemper, parvo, bordetella,
                kennel cough, lepto or lyme, list it under vaccines with the date it was given and the next due date.
                Turn dates like "last Tuesday", "March 3" or "3/3/25" into YYYY-MM-DD.
                Only write a visit summary if the notes describe a vet visit.
                Keep the owner's wording for health notes, just shorter. Today is \(Date.now.formatted(date: .complete, time: .omitted)).
                """)
            let response = try await session.respond(to: "Notes:\n\(notes)", generating: PaperFields.self)
            var draft = response.content.draft
            // Unlike a vet paper, the owner's own notes usually name the dog.
            draft.name = response.content.profile.draft.name
            return draft
        }
        #endif
        throw Failure.unavailable
    }

    /// The most text the on-device model can read in one go, with room left for its answer.
    static let paperLimit = 5000

    /// Reads the words from a scanned or photographed vet paper (already turned into text on this
    /// iPhone) and picks out profile fields, vaccines, and a short summary of the visit.
    static func readPaper(_ text: String) async throws -> DogDraft {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            let session = LanguageModelSession(instructions: """
                You read the text of a vet paper, like a visit summary, invoice or vaccine certificate,
                and copy facts about the dog into fields. The text came from a camera, so expect odd line breaks.
                Only use facts that are written in the text. Never guess, invent or interpret results.
                Leave a field as an empty string, or 0 for numbers, when the text doesn't say.
                List each vaccine once, with the date given and the next due date if printed.
                The visit summary is two or three plain sentences saying what was done, in the paper's own words.
                Never give medical advice. Today is \(Date.now.formatted(date: .long, time: .omitted)).
                """)
            let response = try await session.respond(to: "Vet paper:\n\(text.prefix(paperLimit))", generating: PaperFields.self)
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

    /// Rewords a Daily challenge question so it sounds fun. The meaning, the names and any
    /// numbers stay the same; if the new wording drops the dog's name, or isn't a question, the
    /// original is kept. The answer is never decided here.
    static func reword(question: String, mustKeep name: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            let session = LanguageModelSession(instructions: """
                You reword quiz questions for a dog owner so they sound playful and warm.
                Keep the exact same meaning, every name, and every number or time span.
                One short sentence ending with a question mark. No emoji. Don't add facts or hints.
                """)
            let response = try await session.respond(to: question)
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"")))
            guard text.hasSuffix("?"), text.contains(name), text.count <= 140, !text.contains("\n") else { return question }
            return text
        }
        #endif
        throw Failure.unavailable
    }

    /// A few tiny funny captions for a watch page (2 to 5 words each). Anything too long,
    /// empty or odd is dropped. Used by FunnyLines.
    static func funnyLines(about topic: String, examples: [String]) async throws -> [String] {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            let session = LanguageModelSession(instructions: """
                You write tiny, funny, kind captions for a dog app on Apple Watch.
                Each caption is 2 to 4 words and at most 20 characters. No emoji, quotes, hashtags or numbering.
                Nothing rude, gross or mean. Write 6 captions, one per line, and nothing else.
                """)
            let response = try await session.respond(to: "Topic: \(topic). The style is like: \(examples.prefix(4).joined(separator: "; ")).")
            let trims = CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"-•*0123456789.)"))
            return response.content.split(separator: "\n")
                .map { $0.trimmingCharacters(in: trims) }
                .filter { (3...Taglines.maxLength).contains($0.count) && !$0.contains(":") }
        }
        #endif
        throw Failure.unavailable
    }

    /// One short heads up about the next hour of weather for a walk, from Apple Weather's
    /// forecast facts only. It never adds numbers or conditions of its own.
    static func weatherTake(facts: String, activity: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            let session = LanguageModelSession(instructions: """
                You give a dog walker one short, friendly heads up about the next hour of weather.
                Use only the forecast facts given. Never invent numbers, times or conditions.
                Mention paws, water, shade or a towel only when the facts call for it (heat, cold, rain).
                One sentence, at most 18 words. No emoji.
                """)
            let response = try await session.respond(to: "Activity: \(activity). Forecast: \(facts)")
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"")))
            guard !text.isEmpty, text.count <= 160, !text.contains("\n") else { throw Failure.unavailable }
            return text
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

/// Reads the YYYY-MM-DD dates the model writes.
enum DateText {
    static func parse(_ text: String) -> Date? {
        let parser = DateFormatter()
        parser.dateFormat = "yyyy-MM-dd"
        parser.locale = Locale(identifier: "en_US_POSIX")
        return parser.date(from: text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// "2027-03-14 15:30" or just "2027-03-14". Returns the date and whether a time was given.
    static func parseAppointment(_ text: String) -> (date: Date, hasTime: Bool)? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd HH:mm"
        if let date = parser.date(from: clean) { return (date, true) }
        if let date = parse(String(clean.prefix(10))) { return (date, false) }
        return nil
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
    // From a vet paper
    var vaccines: [VaccineDraft] = []
    var visitTitle = ""
    var visitDate: Date?
    var visitSummary = ""
    /// Results the paper itself marks as high, low or abnormal, copied word for word.
    var flagged: [String] = []
    /// Questions the person might ask their vet. Written by the AI, clearly labeled, never advice.
    var vetQuestions: [String] = []
    /// The next visit, if the paper prints one. Offered for the Calendar, never saved on its own.
    var nextAppointment: Date?
    var nextAppointmentHasTime = false

    /// The note saved with the vet record: the summary, anything the paper flagged, and the questions.
    var recordNotes: String {
        var parts = [visitSummary]
        if !flagged.isEmpty {
            parts.append("Marked high, low or abnormal on the paper:\n" + flagged.map { "• \($0)" }.joined(separator: "\n"))
        }
        if !vetQuestions.isEmpty {
            parts.append("Questions you might ask your vet (written by on-device AI, not medical advice):\n"
                         + vetQuestions.map { "• \($0)" }.joined(separator: "\n"))
        }
        return parts.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    struct VaccineDraft: Equatable {
        var name: String
        var given: Date
        var due: Date?
    }

    /// Keys of vaccine suggestions look like "vaccine.0".
    static func vaccineIndex(_ key: String) -> Int? {
        key.hasPrefix("vaccine.") ? Int(key.dropFirst("vaccine.".count)) : nil
    }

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
        for (index, shot) in vaccines.enumerated() {
            let suggested = shot.due == nil ? VaccineCatalog.suggestedDue(name: shot.name, given: shot.given, hadBefore: false, birthday: nil) : nil
            let due = shot.due.map { ", next due \($0.formatted(date: .abbreviated, time: .omitted))" }
                ?? suggested.map { ", next due about \($0.formatted(date: .abbreviated, time: .omitted)) (usual timing)" } ?? ""
            add("vaccine.\(index)", "Vaccine", "\(shot.name): given \(shot.given.formatted(date: .abbreviated, time: .omitted))\(due)")
        }
        if !visitSummary.isEmpty || !visitTitle.isEmpty {
            let when = visitDate.map { " (\($0.formatted(date: .abbreviated, time: .omitted)))" } ?? ""
            add("visit", "Vet record", "\(visitTitle.isEmpty ? "Vet visit" : visitTitle)\(when)\n\(recordNotes)")
        }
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
struct VaccineLine {
    @Guide(description: "Vaccine name, like Rabies, DHPP, Bordetella or Leptospirosis")
    var name: String
    @Guide(description: "Date given as YYYY-MM-DD, empty if not printed")
    var given: String
    @Guide(description: "Next due date as YYYY-MM-DD, empty if not printed")
    var due: String
}

@available(iOS 26.0, *)
@Generable
struct PaperFields {
    @Guide(description: "Facts about the dog found on the paper")
    var profile: ProfileFields
    @Guide(description: "Each vaccine listed on the paper")
    var vaccines: [VaccineLine]
    @Guide(description: "A short title for this paper, like Yearly checkup or Dental cleaning")
    var visitTitle: String
    @Guide(description: "Date of the visit as YYYY-MM-DD, empty if not printed")
    var visitDate: String
    @Guide(description: "Two or three plain sentences on what was done, using only the paper's words")
    var visitSummary: String
    @Guide(description: "Test results the paper itself marks as high, low or abnormal (for example with H, L or an asterisk), copied exactly with value and unit. Empty if none are marked")
    var flagged: [String]
    @Guide(description: "Up to three short, neutral questions the owner could ask the vet about what is on the paper. Questions only, never advice or a diagnosis. Empty if the paper is just an invoice or vaccine card")
    var vetQuestions: [String]
    @Guide(description: "The next appointment or recheck date printed on the paper, as YYYY-MM-DD HH:mm in 24-hour time, or YYYY-MM-DD if no time is printed. Empty if the paper doesn't give one. Never guess")
    var nextAppointment: String

    var draft: DogDraft {
        var d = profile.draft
        // A vet paper names the clinic, not the dog's name we already have; keep the name out.
        d.name = ""
        d.vaccines = vaccines.compactMap { line in
            let name = line.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            let given = DateText.parse(line.given) ?? DateText.parse(visitDate) ?? .now
            return DogDraft.VaccineDraft(name: name, given: min(given, .now), due: DateText.parse(line.due))
        }
        d.visitTitle = visitTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        d.visitDate = DateText.parse(visitDate).map { min($0, .now) }
        d.visitSummary = visitSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        d.flagged = flagged.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        d.vetQuestions = Array(vetQuestions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(3))
        // Only a date still ahead is worth putting on the calendar.
        if let appointment = DateText.parseAppointment(nextAppointment),
           appointment.date >= Calendar.current.startOfDay(for: .now) {
            d.nextAppointment = appointment.date
            d.nextAppointmentHasTime = appointment.hasTime
        }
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
