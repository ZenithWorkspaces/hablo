import AVFoundation
import Combine
import Foundation
import Speech

struct HeardSpeech: Equatable {
    var best: String
    var alternatives: [String]

    var lines: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for line in [best] + alternatives {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = AnswerCheck.normalize(trimmed)
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }

    static let empty = HeardSpeech(best: "", alternatives: [])
}

@MainActor
final class SpeechCapture: ObservableObject {
    @Published private(set) var transcript = ""
    @Published private(set) var isListening = false
    @Published private(set) var isAvailable = true

    private let recognizer: SFSpeechRecognizer?
    private let engine = AVAudioEngine()

    /// Spanish, not the phone language. An English recognizer turns "tuve" into the wrong words.
    init(localeIdentifier: String = "es-MX") {
        let preferred = Locale(identifier: localeIdentifier)
        let mexico = Locale(identifier: "es-MX")
        let spain = Locale(identifier: "es-ES")
        recognizer = SFSpeechRecognizer(locale: preferred)
            ?? SFSpeechRecognizer(locale: mexico)
            ?? SFSpeechRecognizer(locale: spain)
    }
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var tapInstalled = false
    private var alternatives: [String] = []
    private var sawFinal = false

    func prepare() async -> Bool {
        let speech = await requestSpeechAccess()
        let mic = await requestMicrophoneAccess()
        let ready = speech && mic && recognizer?.isAvailable != false
        isAvailable = ready
        return ready
    }

    func start(hints: [String] = []) throws {
        guard let recognizer, recognizer.isAvailable else {
            isAvailable = false
            throw CaptureError.unavailable
        }
        stop()
        transcript = ""
        alternatives = []
        sawFinal = false
        let recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        recognitionRequest.shouldReportPartialResults = true
        // A missing on-device Spanish model must not blank the transcript. Server recognition stays allowed.
        recognitionRequest.requiresOnDeviceRecognition = false
        let phrases = Self.hints(hints)
        if !phrases.isEmpty {
            recognitionRequest.contextualStrings = phrases
        }
        request = recognitionRequest
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { throw CaptureError.unavailable }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak recognitionRequest] buffer, _ in
            recognitionRequest?.append(buffer)
        }
        tapInstalled = true
        engine.prepare()
        try engine.start()
        isListening = true
        task = recognizer.recognitionTask(with: recognitionRequest) { [weak self] result, _ in
            guard let result else { return }
            let best = result.bestTranscription.formattedString
            let others = result.transcriptions.map(\.formattedString)
            let final = result.isFinal
            Task { @MainActor in
                guard let self else { return }
                self.transcript = best
                self.alternatives = others
                if final { self.sawFinal = true }
            }
        }
    }

    /// End the utterance and keep the final text. Cancelling immediately drops a short word like "tuve".
    func finish() async -> HeardSpeech {
        request?.endAudio()
        let deadline = Date().addingTimeInterval(0.7)
        while !sawFinal && Date() < deadline {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        var heard = HeardSpeech(best: transcript, alternatives: alternatives)
        if heard.best.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let backup = heard.alternatives.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            heard.best = backup
        }
        tearDown(cancelTask: true)
        return heard
    }

    func markUnavailable() {
        isAvailable = false
        stop()
    }

    func stop() {
        tearDown(cancelTask: true)
    }

    private func tearDown(cancelTask: Bool) {
        if engine.isRunning {
            engine.stop()
        }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if cancelTask {
            task?.cancel()
        }
        request = nil
        task = nil
        isListening = false
    }

    private static func hints(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var phrases: [String] = []
        for item in raw {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.lowercased()
            guard !trimmed.isEmpty, trimmed.count <= 80, seen.insert(key).inserted else { continue }
            phrases.append(trimmed)
            if phrases.count == 10 { break }
        }
        return phrases
    }

    private func requestSpeechAccess() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    private func requestMicrophoneAccess() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { allowed in
                continuation.resume(returning: allowed)
            }
        }
    }

    enum CaptureError: Error {
        case unavailable
    }
}
