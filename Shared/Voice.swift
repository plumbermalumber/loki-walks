import AVFoundation

/// Says short lines out loud: "Pee logged. Hydrant secured." or "10 minutes of play."
/// iPhone: through AirPods or headphones when they're connected, otherwise the speaker,
/// which follows the silent switch. The watch never uses its own speaker: it hands lines to the iPhone.
/// Other audio (music, podcasts) dips for a moment instead of stopping.
enum Voice {
    private static let synth = AVSpeechSynthesizer()
    private static let delegate = Finisher()

    /// Audio setup can take a moment, so it all happens here, never on the main thread,
    /// so buttons stay instant.
    private static let queue = DispatchQueue(label: "loki.voice", qos: .userInitiated)

    /// Safe to call from anywhere.
    static func say(_ text: String, enabled: Bool = true) {
        guard enabled, !text.isEmpty else { return }
        queue.async { speak(text) }
    }

    /// True while AirPods press-to-log is listening (iPhone). The audio is already set up then,
    /// and changing it would hand the AirPods presses back to another app, so it's left as is.
    nonisolated(unsafe) static var keepSession = false

    private static func speak(_ text: String) {
        let session = AVAudioSession.sharedInstance()
        if !keepSession {
            do {
                #if os(watchOS)
                try session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
                #else
                if headphonesConnected {
                    try session.setCategory(.playback, mode: .voicePrompt,
                                            options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
                } else {
                    // Ambient follows the silent switch, so a quiet phone stays quiet.
                    try session.setCategory(.ambient, mode: .default, options: [.duckOthers])
                }
                #endif
                try session.setActive(true)
            } catch {
                return
            }
        }
        if synth.delegate == nil { synth.delegate = delegate }
        if synth.isSpeaking { synth.stopSpeaking(at: .word) }
        let line = AVSpeechUtterance(string: text)
        // Natural pace and pitch. Speeding up or raising the pitch is what makes it sound robotic.
        line.rate = AVSpeechUtteranceDefaultSpeechRate
        line.pitchMultiplier = 1.0
        line.preUtteranceDelay = 0.05
        line.voice = bestVoice
        synth.speak(line)
    }

    /// The voice picked in Settings, or else the most natural one on this device:
    /// Premium first, then Enhanced, skipping the novelty voices.
    static var bestVoice: AVSpeechSynthesisVoice? {
        lock.lock()
        let hit = cached
        lock.unlock()
        if let hit, hit.at > Date().addingTimeInterval(-60) { return hit.voice }
        let voice = pickVoice()
        lock.lock()
        cached = (voice, Date())
        lock.unlock()
        return voice
    }

    /// Looked up at most once a minute: the voice list is slow to read.
    private static var cached: (voice: AVSpeechSynthesisVoice?, at: Date)?

    /// Forget the cached voice, after a new one is picked.
    static func refresh() {
        lock.lock()
        cached = nil
        lock.unlock()
    }

    private static let lock = NSLock()

    private static func pickVoice() -> AVSpeechSynthesisVoice? {
        let defaults = UserDefaults.standard
        if let id = defaults.string(forKey: chosenKey), let voice = AVSpeechSynthesisVoice(identifier: id) {
            return voice
        }
        let natural = naturalVoices()
        // The watch can't use the iPhone's voices, but it may have the same one by name.
        if let name = defaults.string(forKey: nameKey),
           let match = (natural + AVSpeechSynthesisVoice.speechVoices()).first(where: { $0.name == name }) {
            return match
        }
        return natural.first ?? AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
    }

    static let chosenKey = "voice.id"
    static let nameKey = "voice.name"

    /// Voices in this language, best sounding first.
    static func naturalVoices() -> [AVSpeechSynthesisVoice] {
        let lang = AVSpeechSynthesisVoice.currentLanguageCode()
        let family = String(lang.prefix(2))
        let liked = ["Ava", "Zoe", "Evan", "Nathan", "Joelle", "Noelle", "Samantha", "Tom"]
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(family) && !$0.voiceTraits.contains(.isNoveltyVoice) && $0.quality != .default }
            .sorted { a, b in
                if a.quality != b.quality { return a.quality.rawValue > b.quality.rawValue }
                if (a.language == lang) != (b.language == lang) { return a.language == lang }
                let ia = liked.firstIndex { a.name.hasPrefix($0) } ?? 99
                let ib = liked.firstIndex { b.name.hasPrefix($0) } ?? 99
                return ia < ib
            }
    }

    #if !os(watchOS)
    /// True when AirPods, headphones, a car or a speaker are what's playing on this iPhone.
    static var headphonesConnected: Bool {
        let wired: [AVAudioSession.Port] = [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .airPlay, .carAudio, .usbAudio]
        return AVAudioSession.sharedInstance().currentRoute.outputs.contains { wired.contains($0.portType) }
    }
    #endif

    /// Lets other audio come back up once the line is said.
    private final class Finisher: NSObject, AVSpeechSynthesizerDelegate {
        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
            Voice.queue.async {
                guard !synthesizer.isSpeaking, !Voice.keepSession else { return }
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }
}
