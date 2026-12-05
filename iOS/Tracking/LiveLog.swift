import Foundation

/// One way to log a pee or poop during a walk, wherever it was tapped: the live screen, the lock
/// screen, the Dynamic Island or an AirPods press. It counts for the dogs on the walk (on this
/// iPhone or on the watch), tells the watch so it doesn't ask about it later, and says it out loud.
@MainActor
enum LiveLog {
    /// `lockScreen`: also light up the lock screen with "Pee logged", for taps made there.
    /// `alwaysSay`: say it out loud even if spoken lines are off (a nod or shake has no other way to confirm).
    @discardableResult
    static func bathroom(_ type: BathroomType, lockScreen: Bool, alwaysSay: Bool = false) -> (badge: Badge, dogName: String)? {
        let tracker = PhoneTracker.shared
        let mirror = WatchMirror.shared
        let onWatch = !tracker.isActive && mirror.latest != nil
        let ids: [UUID]
        if tracker.isActive {
            ids = tracker.dogIDs
        } else if onWatch, !mirror.dogIDs.isEmpty {
            ids = mirror.dogIDs
        } else {
            ids = DataController.shared.defaultDogIDs()
        }
        let reward = DataController.shared.logBathroom(type, dogIDs: ids)
        if tracker.isActive { tracker.noteBathroom(type, push: !lockScreen) }
        if onWatch {
            mirror.noteBathroom(type)
            if !lockScreen { mirror.refreshLockScreen() }
            Task { await mirror.send(PhoneCommand(logged: type)) }
        }
        if lockScreen { LiveFeedback.confirm(type) }
        Voice.say(Quips.spoken(type), enabled: alwaysSay || ChimeSettings.load().speaks)
        return reward
    }
}
