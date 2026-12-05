import Foundation

/// The little funny line under each watch page's title (Walk, Jog, Play, Pee & Poop, Mood).
/// A new one each time the page shows. These built-in lines always work. If on-device AI is on
/// (and "Fresh funny lines" is on), the iPhone writes new ones now and then and sends them along.
enum Taglines {
    static let builtIn: [String: [String]] = [
        "walk": [
            "Sniff stops welcome",
            "Trees are voicemail",
            "Mailbox inspector",
            "Leash on, joy up",
            "Squirrel patrol",
            "Nose down, tail up",
            "Neighborhood news tour",
            "Smell the hydrant",
            "One more block?",
            "Walkies time",
            "Pee-mail route",
            "Certified good walker"
        ],
        "jog": [
            "Zoomies, but organized",
            "Cardio with a tail",
            "Run now, nap later",
            "Fast paws, happy heart",
            "Outrun the mailman",
            "Tongue out, ears up",
            "Personal trainer: dog",
            "Speedy business only",
            "Zoomies with a plan",
            "Four legs beat two"
        ],
        "play": [
            "Fetch, tug, chaos",
            "Throw it. Again.",
            "Ball is life",
            "Squeaky symphony",
            "Tug of war champion",
            "Cute chaos",
            "The zoomie hour",
            "Pro fetch athlete",
            "Fun is a full-time job",
            "Couch? Never heard"
        ],
        "bathroom": [
            "Log the business",
            "Number one, number two",
            "Official potty report",
            "Nature called. Again.",
            "Grass inspected",
            "The scoop on the poop",
            "Every drop counts",
            "Bag it, tag it, log it",
            "Breaking potty news",
            "Mission: accomplished"
        ],
        "mood": [
            "How's the pup?",
            "Tail wag check",
            "Pup vibe check",
            "Happy? Sleepy? Chaos?",
            "Read the ears",
            "Feelings, but furry",
            "What's the tail say?",
            "Mood ring, dog edition",
            "Zoomies or snoozies?",
            "Pup feelings, logged"
        ]
    ]

    /// What each page is about, for the AI writing new lines.
    static let topics: [String: String] = [
        "walk": "taking a dog for a walk",
        "jog": "jogging or running with a dog",
        "play": "playing with a dog (fetch, tug, toys)",
        "bathroom": "a dog peeing and pooping outside",
        "mood": "checking how a dog is feeling"
    ]

    /// Longest line that fits on one line on the smallest watch.
    static let maxLength = 22

    /// A random line for the page, from the built-in ones and any fresh AI ones.
    static func random(_ key: String, extra: [String]? = nil) -> String {
        let all = ((builtIn[key] ?? []) + (extra ?? [])).filter { $0.count <= maxLength }
        return all.randomElement() ?? ""
    }
}
