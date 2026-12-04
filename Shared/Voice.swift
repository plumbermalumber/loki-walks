import AVFoundation

/// Says short lines out loud: "Pee logged. Hydrant secured." or "10 minutes of play."
/// iPhone: through AirPods or headphones when they're connected, otherwise the speaker,
/// which follows the silent switch. Apple Watch: through its speaker or connected AirPods.
/// Other audio (music, podcasts) dips for a moment instead of stopping.
enum Voice {
    private static let synth = AVSpeechSynthesizer()
    private static let delegate = Finisher()

    /// Safe to call from anywhere; it hops to the main thread.
    static func say(_ text: String, enabled: Bool = true) {
        guard enabled, !text.isEmpty else { return }
        DispatchQueue.main.async { speak(text) }
    }

    private static func speak(_ text: String) {
        let session = AVAudioSession.sharedInstance()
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
        synth.delegate = delegate
        if synth.isSpeaking { synth.stopSpeaking(at: .word) }
        let line = AVSpeechUtterance(string: text)
        line.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
        line.pitchMultiplier = 1.1
        line.voice = AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
        synth.speak(line)
    }

    #if !os(watchOS)
    private static var headphonesConnected: Bool {
        let wired: [AVAudioSession.Port] = [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .airPlay, .carAudio, .usbAudio]
        return AVAudioSession.sharedInstance().currentRoute.outputs.contains { wired.contains($0.portType) }
    }
    #endif

    /// Lets other audio come back up once the line is said.
    private final class Finisher: NSObject, AVSpeechSynthesizerDelegate {
        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
            guard !synthesizer.isSpeaking else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
