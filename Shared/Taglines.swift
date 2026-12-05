import Foundation

/// The little funny line under each watch page's title (Walk, Jog, Play, Pee & Poop, Mood).
/// A new one each time the page shows. These built-in lines always work. If on-device AI is on
/// (and "Fresh funny lines" is on), the iPhone writes new ones now and then and sends them along.
enum Taglines {
    static let builtIn: [String: [String]] = [
        "walk": [
            "Sniff stops welcome",
            "Every tree is a voicemail",
            "Professional mailbox inspector",
            "Leash goes on, joy goes up",
            "Squirrel patrol, on duty",
            "Nose to the ground, always",
            "The neighborhood news tour",
            "Slow down, smell the hydrant",
            "One more block? One more block",
            "Walkies, the main event",
            "Pee-mail delivery route",
            "Certified good walker"
        ],
        "jog": [
            "Zoomies, but organized",
            "Cardio with a tail",
            "Run now, nap later",
            "Fast paws, happy heart",
            "Outrun the mail truck",
            "Tongue out, ears flapping",
            "Personal trainer: dog",
            "Speedy business only",
            "The zoomies have a plan",
            "Four legs beat two"
        ],
        "play": [
            "Fetch, tug, general chaos",
            "Throw it. Again. Again.",
            "Ball is life",
            "Squeaky toy symphony",
            "Tug of war champion",
            "Chaos, but make it cute",
            "The zoomie hour",
            "Professional fetch athlete",
            "Fun is a full-time job",
            "Couch? Never heard of it"
        ],
        "bathroom": [
            "Log the business",
            "Number one, number two",
            "Official potty report",
            "Nature called. Again.",
            "Grass inspection complete",
            "The scoop on the poop",
            "Every drop counts",
            "Bag it, tag it, log it",
            "Potty news, breaking now",
            "Mission: accomplished"
        ],
        "mood": [
            "How's the pup feeling?",
            "Tail wag check",
            "Vibe check, pup edition",
            "Happy? Sleepy? Chaotic?",
            "Read the ears",
            "Feelings, but furry",
            "What's the tail saying?",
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

    /// A random line for the page, from the built-in ones and any fresh AI ones.
    static func random(_ key: String, extra: [String]? = nil) -> String {
        let all = (builtIn[key] ?? []) + (extra ?? [])
        return all.randomElement() ?? ""
    }
}
