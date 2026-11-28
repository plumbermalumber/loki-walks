import Foundation

/// A suggested daily activity range. This is general guidance, not a vet's prescription.
struct GoalAdvice {
    var range: ClosedRange<Int>
    var reason: String
}

enum Goals {
    static let minimum = 10
    static let maximum = 150

    static func ageInMonths(birthday: Date?, now: Date = .now) -> Int? {
        guard let birthday else { return nil }
        return Calendar.current.dateComponents([.month], from: birthday, to: now).month
    }

    /// Rough starting points that most pet-care guidance agrees on.
    /// Puppies: about 5 minutes per month of age, twice a day.
    /// Seniors and giant breeds: gentler, to protect joints.
    static func suggestion(size: DogSize, birthday: Date?, now: Date = .now) -> GoalAdvice {
        if let months = ageInMonths(birthday: birthday, now: now) {
            if months < 12 {
                let perDay = max(minimum, months * 5 * 2)
                return GoalAdvice(range: perDay...perDay, reason: "puppy, \(months) months")
            }
            let seniorAge = (size == .large || size == .giant) ? 7 : 9
            if months / 12 >= seniorAge {
                return GoalAdvice(range: 30...60, reason: "\(size.title.lowercased()) senior")
            }
        }
        switch size {
        case .small: return GoalAdvice(range: 30...60, reason: "small adult")
        case .medium: return GoalAdvice(range: 45...90, reason: "medium adult")
        case .large: return GoalAdvice(range: 60...90, reason: "large adult")
        case .giant: return GoalAdvice(range: 30...60, reason: "giant breed, easy on the joints")
        }
    }

    static func defaultGoal(size: DogSize, birthday: Date?) -> Int {
        suggestion(size: size, birthday: birthday).range.lowerBound
    }

    /// A short, slightly cheeky reaction to the goal someone picked.
    static func reaction(goal: Int, advice: GoalAdvice) -> String {
        if goal < advice.range.lowerBound { return "Easy mode. Fine for seniors and couch scholars." }
        if goal <= advice.range.upperBound { return "Right in the sweet spot." }
        if goal <= advice.range.upperBound + 30 { return "Ambitious. Run it by your vet first." }
        return "Marathon dog? Your vet should sign off."
    }
}
