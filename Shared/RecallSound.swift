import AVFoundation
import Foundation

/// One consistent "come back" sound: two rising whistle chirps.
/// It only works once a dog has learned that this sound means a treat (see the training guide).
/// Made in code, so there's no sound file to ship.
final class RecallSound {
    static let shared = RecallSound()

    private var player: AVAudioPlayer?
    private lazy var wav: Data = Self.makeWAV()

    func play() {
        let session = AVAudioSession.sharedInstance()
        #if os(watchOS)
        try? session.setCategory(.playback, mode: .default, policy: .default, options: [])
        #else
        try? session.setCategory(.playback, mode: .default, options: [.duckOthers])
        #endif
        try? session.setActive(true)
        player = try? AVAudioPlayer(data: wav)
        player?.volume = 1
        player?.play()
        // Let music or podcasts come back to full volume once the chirps finish.
        let length = (player?.duration ?? 1.5) + 0.2
        DispatchQueue.main.asyncAfter(deadline: .now() + length) { [weak self] in
            guard self?.player?.isPlaying != true else { return }
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    /// Two chirps sweeping 2.2 to 3.4 kHz, a range people and dogs both hear well, then a repeat.
    private static func makeWAV() -> Data {
        let rate = 44_100.0
        var samples: [Int16] = []
        func chirp(_ seconds: Double) {
            let count = Int(seconds * rate)
            var phase = 0.0
            for i in 0..<count {
                let t = Double(i) / Double(count)
                let freq = 2_200 + 1_200 * t
                phase += 2 * Double.pi * freq / rate
                let fade = min(1, min(t, 1 - t) * 12)   // soft edges, no clicks
                samples.append(Int16(sin(phase) * fade * 0.9 * Double(Int16.max)))
            }
        }
        func silence(_ seconds: Double) { samples.append(contentsOf: Array(repeating: 0, count: Int(seconds * rate))) }

        for _ in 0..<2 { chirp(0.28); silence(0.12) }
        silence(0.25)
        for _ in 0..<2 { chirp(0.28); silence(0.12) }

        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36) + bytes)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(bytes)
        for s in samples { append(s) }
        return data
    }
}

/// Plain steps for teaching a dog to come to the recall sound. Reward-based training,
/// as recommended by the AKC and Whole Dog Journal; evidence suggests rewards work at least
/// as well as harsher methods.
enum RecallGuide {
    static let steps: [String] = [
        "Start at home where it's quiet. Play the sound, then give a really good treat right away. Repeat 5 to 10 times a session, a few sessions a day.",
        "After a few days your dog should perk up at the sound. Now play it when they're a few steps away, and treat the moment they reach you.",
        "Slowly add distance and small distractions. Outside, keep them on a leash or long line until they come every time.",
        "Always reward. Never use the sound for something they dislike, like baths, nail trims or leaving the park.",
        "Keep it special. Don't overuse it, and stop if your dog seems stressed by it."
    ]

    static let caveat = "It takes weeks of practice and works best up close, since a watch speaker is quiet. It's a training tool, not a replacement for a leash."
}
