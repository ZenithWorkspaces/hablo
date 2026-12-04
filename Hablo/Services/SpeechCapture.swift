import AVFoundation
import Combine
import Foundation
import Speech

@MainActor
final class SpeechCapture: ObservableObject {
    @Published private(set) var transcript = ""
    @Published private(set) var isListening = false
    @Published private(set) var isAvailable = true

    private let recognizer: SFSpeechRecognizer?
    private let engine = AVAudioEngine()

    init(localeIdentifier: String = "es-MX") {
        recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier))
            ?? SFSpeechRecognizer(locale: Locale(identifier: "es-MX"))
            ?? SFSpeechRecognizer(locale: Locale(identifier: "es-ES"))
    }
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var tapInstalled = false

    func prepare() async -> Bool {
        let speech = await requestSpeechAccess()
        let mic = await requestMicrophoneAccess()
        let ready = speech && mic && recognizer?.isAvailable != false
        isAvailable = ready
        return ready
    }

    func start() throws {
        guard let recognizer, recognizer.isAvailable else {
            isAvailable = false
            throw CaptureError.unavailable
        }
        stop()
        transcript = ""
        let recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        recognitionRequest.shouldReportPartialResults = true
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
            let text = result.bestTranscription.formattedString
            Task { @MainActor in
                self?.transcript = text
            }
        }
    }

    func markUnavailable() {
        isAvailable = false
        stop()
    }

    func stop() {
        if engine.isRunning {
            engine.stop()
        }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        isListening = false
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
