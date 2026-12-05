import AVFoundation
import MediaPlayer
import UIKit

/// Optional (Settings, Activity timer and voice): during a walk, press the AirPods stem once to log
/// a pee, twice for a poop. AirPods (and most wired and Bluetooth headphones) send their presses
/// to whichever app is "now playing", so LOKI plays silence while the walk runs to be that app.
/// The catch, said plainly in Settings: it can't work while music or a podcast is playing, because
/// then the presses belong to that app. Starting music turns it off for the rest of the walk.
@MainActor
final class AirPodsPresses {
    static let shared = AirPodsPresses()
    static let key = "airpods.pressToLog"

    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }

    private var player: AVAudioPlayer?
    private var targets: [Any] = []
    private var interruption: NSObjectProtocol?
    private(set) var running = false

    /// Starts listening for presses, if it's switched on. Safe to call more than once.
    func start(title: String) {
        guard Self.isOn, !running else { return }
        let session = AVAudioSession.sharedInstance()
        // Music or a podcast is already playing: the presses belong to that app. Leave it alone.
        guard !session.isOtherAudioPlaying else { return }
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
            let player = try AVAudioPlayer(data: Self.silence)
            player.numberOfLoops = -1
            player.volume = 0
            player.prepareToPlay()
            guard player.play() else { return }
            self.player = player
        } catch {
            return
        }
        running = true
        let center = MPRemoteCommandCenter.shared()
        // One press: play/pause (AirPods send either). Two presses: next track.
        targets = [
            center.togglePlayPauseCommand.addTarget { [weak self] _ in self?.pressed(.pee) ?? .commandFailed },
            center.pauseCommand.addTarget { [weak self] _ in self?.pressed(.pee) ?? .commandFailed },
            center.playCommand.addTarget { [weak self] _ in self?.pressed(.pee) ?? .commandFailed },
            center.nextTrackCommand.addTarget { [weak self] _ in self?.pressed(.poop) ?? .commandFailed }
        ]
        for command in [center.togglePlayPauseCommand, center.pauseCommand, center.playCommand, center.nextTrackCommand] {
            command.isEnabled = true
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: "Press once: pee. Twice: poop.",
            MPNowPlayingInfoPropertyPlaybackRate: 1.0
        ]
        Voice.keepSession = true
        // Music started (or a call came in): it takes over the presses, so stop for this walk.
        interruption = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,
                                                              object: nil, queue: .main) { _ in
            Task { @MainActor in AirPodsPresses.shared.stop() }
        }
    }

    func stop() {
        guard running else { return }
        running = false
        Voice.keepSession = false
        if let interruption { NotificationCenter.default.removeObserver(interruption) }
        interruption = nil
        let center = MPRemoteCommandCenter.shared()
        for target in targets {
            center.togglePlayPauseCommand.removeTarget(target)
            center.pauseCommand.removeTarget(target)
            center.playCommand.removeTarget(target)
            center.nextTrackCommand.removeTarget(target)
        }
        targets = []
        player?.stop()
        player = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func pressed(_ type: BathroomType) -> MPRemoteCommandHandlerStatus {
        guard running else { return .commandFailed }
        // Keep "playing", so the next press comes here too.
        if player?.isPlaying == false { player?.play() }
        LiveLog.bathroom(type, lockScreen: UIApplication.shared.applicationState != .active)
        return .success
    }

    /// One second of silence as a tiny WAV file, made in memory.
    private static let silence: Data = {
        let rate: UInt32 = 8000
        let samples = Int(rate)
        var data = Data()
        func put32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func put16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); put32(UInt32(36 + samples * 2))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); put32(16); put16(1); put16(1)
        put32(rate); put32(rate * 2); put16(2); put16(16)
        data.append(contentsOf: Array("data".utf8)); put32(UInt32(samples * 2))
        data.append(Data(count: samples * 2))
        return data
    }()
}
