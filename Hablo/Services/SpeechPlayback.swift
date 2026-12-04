import AVFoundation
import Foundation

@MainActor
final class SpeechPlayback: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var continuation: CheckedContinuation<Void, Never>?
    private var pending: [AVSpeechUtterance] = []
    private var ignoreCancel = false
    var rate: Float = 0.46

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String, audio: Data? = nil, language: String = "es") async {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty || (audio?.isEmpty == false) else { return }
        if let audio, !audio.isEmpty {
            stop()
            if play(data: audio) {
                await withCheckedContinuation { (wait: CheckedContinuation<Void, Never>) in
                    continuation = wait
                }
                return
            }
        }
        await speak(pieces: [SpeechBit(text: cleaned, language: language)])
    }

    func speak(pieces: [SpeechBit]) async {
        stop()
        let utterances = pieces.compactMap { piece -> AVSpeechUtterance? in
            let text = piece.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = piece.language == "es" ? Self.spanishVoice() : Self.englishVoice()
            utterance.rate = rate
            return utterance
        }
        guard let first = utterances.first else { return }
        pending = Array(utterances.dropFirst())
        await withCheckedContinuation { (wait: CheckedContinuation<Void, Never>) in
            continuation = wait
            synthesizer.speak(first)
        }
    }

    func stop() {
        pending.removeAll()
        if synthesizer.isSpeaking || player != nil {
            ignoreCancel = true
        }
        synthesizer.stopSpeaking(at: .immediate)
        player?.stop()
        player = nil
        resume()
    }

    private func play(data: Data) -> Bool {
        do {
            let audioPlayer = try AVAudioPlayer(data: data)
            audioPlayer.delegate = self
            player = audioPlayer
            return audioPlayer.play()
        } catch {
            return false
        }
    }

    private func resume() {
        continuation?.resume()
        continuation = nil
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if let next = self.pending.first {
                self.pending.removeFirst()
                synthesizer.speak(next)
            } else {
                self.resume()
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if self.ignoreCancel {
                self.ignoreCancel = false
                return
            }
            self.pending.removeAll()
            self.resume()
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.resume() }
    }

    private static func englishVoice() -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice(language: "en-US")
            ?? AVSpeechSynthesisVoice(language: "en-GB")
            ?? AVSpeechSynthesisVoice(language: "en")
    }

    private static func spanishVoice() -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice(language: "es-MX")
            ?? AVSpeechSynthesisVoice(language: "es-US")
            ?? AVSpeechSynthesisVoice(language: "es-ES")
            ?? AVSpeechSynthesisVoice(language: "es")
    }
}

enum HabloAudioSession {
    static func playback() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.allowBluetoothA2DP, .allowAirPlay])
        try? session.setActive(true)
    }

    static func conversation() {
        let session = AVAudioSession.sharedInstance()
        // Bit 0x4 is AllowBluetooth / AllowBluetoothHFP. The HFP name is not in the
        // Xcode 16.4 SDK that CI uses, and the older name is deprecated later.
        let handsFree = AVAudioSession.CategoryOptions(rawValue: 1 << 2)
        try? session.setCategory(
            .playAndRecord,
            mode: .spokenAudio,
            options: [handsFree, .defaultToSpeaker, .duckOthers]
        )
        try? session.setActive(true)
    }

    static func end() {
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}
