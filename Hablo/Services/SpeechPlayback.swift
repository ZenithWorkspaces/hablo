import AVFoundation
import Foundation

@MainActor
final class SpeechPlayback: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var continuation: CheckedContinuation<Void, Never>?
    private var pending: [AVSpeechUtterance] = []
    private var ignoreCancel = false
    private var tracker: Task<Void, Never>?
    private var pieceHandler: ((Int) -> Void)?
    private var spokenIndex = 0
    /// Heard speed: 1, 0.75, or 0.6.
    var pace: Float = 1 {
        didSet {
            guard oldValue != pace, let player, player.isPlaying else { return }
            player.enableRate = true
            player.rate = SpeechPace.playerRate(desired: pace, rendered: renderedPace)
        }
    }
    /// Speed baked into the current ElevenLabs clip. Player rate makes up the difference.
    var renderedPace: Float = 1
    private var lastAudio: Data?

    var isBusy: Bool {
        synthesizer.isSpeaking || player?.isPlaying == true
    }

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(
        _ text: String,
        audio: Data? = nil,
        language: String = "es",
        renderedPace: Float? = nil,
        pieces: [SpeechBit] = [],
        onPiece: ((Int) -> Void)? = nil
    ) async {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let spokenBits = pieces.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let bits = spokenBits.isEmpty && !cleaned.isEmpty ? [SpeechBit(text: cleaned, language: language)] : spokenBits
        guard !cleaned.isEmpty || (audio?.isEmpty == false) || !bits.isEmpty else { return }
        lastAudio = audio
        if let renderedPace { self.renderedPace = renderedPace }
        if let audio, !audio.isEmpty {
            stop()
            if await playTracked(data: audio, pieces: bits, onPiece: onPiece) {
                return
            }
        }
        await speak(pieces: bits, onPiece: onPiece)
    }

    func speak(pieces: [SpeechBit], onPiece: ((Int) -> Void)? = nil) async {
        stop()
        let utterances = pieces.compactMap { piece -> AVSpeechUtterance? in
            let text = piece.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = piece.language == "es" ? Self.spanishVoice() : Self.englishVoice()
            utterance.rate = SpeechPace.utteranceRate(pace)
            return utterance
        }
        guard let first = utterances.first else { return }
        pending = Array(utterances.dropFirst())
        pieceHandler = onPiece
        spokenIndex = 0
        onPiece?(0)
        await withCheckedContinuation { (wait: CheckedContinuation<Void, Never>) in
            continuation = wait
            synthesizer.speak(first)
        }
    }

    func stop() {
        tracker?.cancel()
        tracker = nil
        pieceHandler = nil
        pending.removeAll()
        if synthesizer.isSpeaking || player != nil {
            ignoreCancel = true
        }
        synthesizer.stopSpeaking(at: .immediate)
        player?.stop()
        player = nil
        resume()
    }

    /// Restarts the clip already in the player at a slower heard speed. Does not end the current speak().
    func replayInPlace(desired: Float) -> Bool {
        guard let player, lastAudio != nil else { return false }
        player.pause()
        player.currentTime = 0
        player.enableRate = true
        player.rate = SpeechPace.playerRate(desired: desired, rendered: renderedPace)
        return player.play()
    }

    private func playTracked(data: Data, pieces: [SpeechBit], onPiece: ((Int) -> Void)?) async -> Bool {
        let rate = SpeechPace.playerRate(desired: pace, rendered: renderedPace)
        guard play(data: data, rate: rate) else { return false }
        let weights = CaptionSync.weights(for: pieces)
        onPiece?(CaptionSync.index(fraction: 0, weights: weights))
        tracker = Task { @MainActor in
            var last = -1
            while !Task.isCancelled {
                guard let player else { return }
                let duration = player.duration
                let fraction = duration > 0 ? min(1, player.currentTime / duration) : 0
                let index = CaptionSync.index(fraction: fraction, weights: weights)
                if index != last {
                    last = index
                    onPiece?(index)
                }
                if !player.isPlaying { return }
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
        }
        await withCheckedContinuation { (wait: CheckedContinuation<Void, Never>) in
            continuation = wait
        }
        tracker?.cancel()
        tracker = nil
        return true
    }

    private func play(data: Data, rate: Float) -> Bool {
        do {
            let audioPlayer = try AVAudioPlayer(data: data)
            audioPlayer.delegate = self
            audioPlayer.enableRate = true
            audioPlayer.rate = SpeechPace.clampPlayer(rate)
            audioPlayer.prepareToPlay()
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
                self.spokenIndex += 1
                let index = self.spokenIndex
                let handler = self.pieceHandler
                synthesizer.speak(next)
                handler?(index)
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

enum CaptionSync {
    static func weights(for pieces: [SpeechBit]) -> [Int] {
        let weights = pieces.map { max(1, $0.text.trimmingCharacters(in: .whitespacesAndNewlines).count) }
        return weights.isEmpty ? [1] : weights
    }

    /// Maps playback progress onto a segment. A fraction of 1 stays on the last segment.
    static func index(fraction: Double, weights: [Int]) -> Int {
        guard !weights.isEmpty else { return 0 }
        let total = weights.reduce(0, +)
        guard total > 0 else { return 0 }
        let clamped = min(max(fraction, 0), 0.999999)
        var walked = 0.0
        for (offset, weight) in weights.enumerated() {
            walked += Double(weight) / Double(total)
            if clamped < walked { return offset }
        }
        return weights.count - 1
    }
}

enum SpeechPace {
    /// ElevenLabs `voice_settings.speed` accepts about 0.7 to 1.2. Slower than that is finished on the player.
    static let elevenMin: Float = 0.7
    static let elevenMax: Float = 1.2
    static let utteranceBase: Float = 0.5

    static func elevenSpeed(_ desired: Float) -> Float {
        min(elevenMax, max(elevenMin, desired))
    }

    static func playerRate(desired: Float, rendered: Float) -> Float {
        clampPlayer(desired / max(rendered, 0.5))
    }

    static func utteranceRate(_ desired: Float) -> Float {
        let rate = utteranceBase * desired
        return min(AVSpeechUtteranceMaximumSpeechRate, max(AVSpeechUtteranceMinimumSpeechRate, rate))
    }

    static func clampPlayer(_ rate: Float) -> Float {
        min(2, max(0.5, rate))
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

    /// Same route as a conversation, without ducking, so the mic is open after the tutor stops talking.
    static func record() {
        let session = AVAudioSession.sharedInstance()
        let handsFree = AVAudioSession.CategoryOptions(rawValue: 1 << 2)
        try? session.setCategory(
            .playAndRecord,
            mode: .spokenAudio,
            options: [handsFree, .defaultToSpeaker]
        )
        try? session.setActive(true)
    }

    static func end() {
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}
