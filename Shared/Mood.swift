import SwiftUI
import AppIntents

/// How a dog seems right now. The score (1 to 5) is only used to draw the chart over time.
enum DogMood: String, Codable, CaseIterable, Identifiable, AppEnum {
    case happy, playful, calm, tired, anxious, grumpy, unwell

    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    /// The face people recognize at a glance.
    var emoji: String {
        switch self {
        case .happy: return "😄"
        case .playful: return "🤪"
        case .calm: return "😌"
        case .tired: return "😴"
        case .anxious: return "😟"
        case .grumpy: return "😠"
        case .unwell: return "🤒"
        }
    }

    /// A few faces in a row, played like a flipbook so a face looks like it's moving:
    /// the silly one sticks its tongue out and back, the sleepy one yawns.
    var frames: [String] {
        switch self {
        case .happy: return ["😄", "😁", "😆", "😁"]
        case .playful: return ["🤪", "😜", "😛", "😝", "😛", "😜"]
        case .calm: return ["😌", "😊", "😌", "🙂"]
        case .tired: return ["😴", "🥱", "😪", "🥱"]
        case .anxious: return ["😟", "😰", "😟", "😥"]
        case .grumpy: return ["😠", "😤", "😠", "😾"]
        case .unwell: return ["🤒", "🤧", "🤒", "😷"]
        }
    }

    var symbol: String {
        switch self {
        case .happy: return "sun.max.fill"
        case .playful: return "tennisball.fill"
        case .calm: return "leaf.fill"
        case .tired: return "moon.zzz.fill"
        case .anxious: return "wind"
        case .grumpy: return "cloud.bolt.fill"
        case .unwell: return "bandage.fill"
        }
    }

    var color: Color {
        switch self {
        case .happy: return .lokiButter
        case .playful: return .lokiPeach
        case .calm: return .lokiMint
        case .tired: return .lokiSky
        case .anxious: return .lokiLilac
        case .grumpy: return .lokiGold
        case .unwell: return .lokiCoral
        }
    }

    var score: Double {
        switch self {
        case .happy, .playful: return 5
        case .calm: return 4
        case .tired: return 3
        case .anxious, .grumpy: return 2
        case .unwell: return 1
        }
    }

    /// What LOKI says back. A little warmth, never a diagnosis.
    func reply(_ name: String) -> String {
        switch self {
        case .happy: return "\(name) is happy. Noted, and approved."
        case .playful: return "\(name) is feeling playful. Hide the socks."
        case .calm: return "\(name) is calm. Peak couch energy."
        case .tired: return "\(name) is tired. Nap scheduled."
        case .anxious: return "\(name) seems anxious. Logged. Extra gentle today."
        case .grumpy: return "\(name) is a bit grumpy. Logged. Snacks may help."
        case .unwell: return "\(name) seems unwell. Logged. If it keeps up, check in with your vet."
        }
    }

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Mood"
    static var caseDisplayRepresentations: [DogMood: DisplayRepresentation] = [
        .happy: DisplayRepresentation(title: "happy", synonyms: ["good", "great", "excited", "content", "cheerful"]),
        .playful: DisplayRepresentation(title: "playful", synonyms: ["hyper", "zoomy", "energetic", "silly", "crazy"]),
        .calm: DisplayRepresentation(title: "calm", synonyms: ["chill", "relaxed", "mellow", "fine", "okay"]),
        .tired: DisplayRepresentation(title: "tired", synonyms: ["sleepy", "lazy", "worn out", "exhausted", "low energy"]),
        .anxious: DisplayRepresentation(title: "anxious", synonyms: ["nervous", "scared", "stressed", "worried", "clingy"]),
        .grumpy: DisplayRepresentation(title: "grumpy", synonyms: ["cranky", "moody", "grouchy", "irritable", "snappy"]),
        .unwell: DisplayRepresentation(title: "unwell", synonyms: ["sick", "ill", "off", "not well", "under the weather", "sad"])
    ]
}


/// A mood logged on the watch, sent to the iPhone to be saved.
struct MoodPayload: Codable {
    var dogIDs: [UUID]
    var mood: DogMood
    var date: Date
}
