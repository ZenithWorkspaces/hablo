import AVFoundation
import Combine
import Foundation
import Speech
import UIKit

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

struct CapturedUtterance: Equatable {
    var wav: Data
    var apple: HeardSpeech
    var hadSpeech: Bool

    static let empty = CapturedUtterance(wav: Data(), apple: .empty, hadSpeech: false)
}

@MainActor
final class SpeechCapture: ObservableObject {
    @Published private(set) var transcript = ""
    /// True only after the engine is running and an input buffer with real audio has arrived.
    @Published private(set) var isLive = false
    @Published private(set) var inputLevel: Float = 0
    @Published private(set) var isAvailable = true

    /// A turn is open and the mic is actually delivering audio. Never true before `engine.start()` succeeds.
    var isListening: Bool { turnOpen && isLive }

    private let recognizer: SFSpeechRecognizer?
    private let engine = AVAudioEngine()
    nonisolated(unsafe) private let lock = NSLock()
    nonisolated(unsafe) private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var tapInstalled = false
    nonisolated(unsafe) private var engineRunning = false
    nonisolated(unsafe) private var discarding = false
    nonisolated(unsafe) private var turnOpen = false
    private var sawFinal = false
    private var alternatives: [String] = []
    nonisolated(unsafe) private var ring = AudioRingBuffer(capacity: 1)
    nonisolated(unsafe) private var endpoint = SpeechEndpoint()
    nonisolated(unsafe) private var utterance: [Float] = []
    nonisolated(unsafe) private var sampleRate: Double = 48_000
    private var inputFormat: AVAudioFormat?
    private var turnWait: CheckedContinuation<CapturedUtterance, Never>?
    private var liveWait: CheckedContinuation<Bool, Never>?
    private var liveTimeout: Task<Void, Never>?
    private var interruptionToken: NSObjectProtocol?
    private var routeToken: NSObjectProtocol?
    nonisolated(unsafe) private var sawReal = false

    init(localeIdentifier: String = "es-MX") {
        let preferred = Locale(identifier: localeIdentifier)
        recognizer = SFSpeechRecognizer(locale: preferred)
            ?? SFSpeechRecognizer(locale: Locale(identifier: "es-MX"))
            ?? SFSpeechRecognizer(locale: Locale(identifier: "es-ES"))
    }

    func prepare() async -> Bool {
        let speech = await requestSpeechAccess()
        let mic = await requestMicrophoneAccess()
        isAvailable = mic
        if !speech || recognizer?.isAvailable == false {
            // Recording can still go to the server. Apple partials stay empty.
        }
        return mic
    }

    /// One playAndRecord engine for the whole lesson. Later turns do not start it again.
    func openSession() throws {
        if engineRunning { return }
        HabloAudioSession.conversation()
        let input = engine.inputNode
        try? input.setVoiceProcessingEnabled(true)
        engine.prepare()
        try engine.start()
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            engine.stop()
            failLive()
            throw CaptureError.unavailable
        }
        engineRunning = true
        sampleRate = format.sampleRate
        inputFormat = format
        ring = AudioRingBuffer(capacity: max(1, Int(sampleRate * 1.5)))
        installTap(format: format)
        observeSession()
        // isLive stays false until a real buffer arrives.
    }

    func closeSession() {
        cancelTurn()
        removeTap()
        if engine.isRunning { engine.stop() }
        engineRunning = false
        failLive()
        if let interruptionToken {
            NotificationCenter.default.removeObserver(interruptionToken)
            self.interruptionToken = nil
        }
        if let routeToken {
            NotificationCenter.default.removeObserver(routeToken)
            self.routeToken = nil
        }
    }

    /// Drop samples while the tutor's own voice is playing, then start a fresh pre-roll.
    func tutorSpeaking(_ speaking: Bool) {
        lock.lock()
        discarding = speaking
        ring.clear()
        let cancel = speaking && turnOpen
        if speaking { turnOpen = false }
        lock.unlock()
        if speaking {
            transcript = ""
            if cancel { cancelTurn() }
        }
    }

    func waitUntilLive(timeout: TimeInterval = 2) async -> Bool {
        if isLive && engineRunning { return true }
        guard engineRunning else { return false }
        return await withCheckedContinuation { (wait: CheckedContinuation<Bool, Never>) in
            liveWait = wait
            liveTimeout?.cancel()
            liveTimeout = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                await MainActor.run {
                    guard let self, let pending = self.liveWait else { return }
                    self.liveWait = nil
                    pending.resume(returning: false)
                }
            }
        }
    }

    func takeTurn(hints: [String], emptyAfter: TimeInterval?) async -> CapturedUtterance {
        guard engineRunning, isLive else { return .empty }
        transcript = ""
        alternatives = []
        sawFinal = false
        startRecognizer(hints: hints)
        lock.lock()
        endpoint = SpeechEndpoint(emptyAfter: emptyAfter)
        let primed = ring.snapshot()
        utterance = primed
        let early = consumeLocked(primed)
        if early == nil {
            turnOpen = true
        }
        lock.unlock()
        feedRecognizer(primed)
        if let early {
            return await finishLockedTurn(samples: primed, hadSpeech: early)
        }
        return await withCheckedContinuation { turnWait = $0 }
    }

    /// The listener tapped done. Keep what was said instead of throwing the buffers away.
    func releaseTurn() {
        lock.lock()
        let samples = utterance
        let hadSpeech = endpoint.heardSpeech && !samples.isEmpty
        turnOpen = false
        lock.unlock()
        Task { await self.completeTurn(samples: samples, hadSpeech: hadSpeech) }
    }

    func cancelTurn() {
        lock.lock()
        turnOpen = false
        utterance = []
        lock.unlock()
        let waiter = turnWait
        turnWait = nil
        stopRecognizer()
        waiter?.resume(returning: .empty)
    }

    func stop() {
        cancelTurn()
        closeSession()
    }

    func markUnavailable() {
        isAvailable = false
        failLive()
        cancelTurn()
    }

    private func installTap(format: AVAudioFormat) {
        removeTap()
        engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.handle(buffer)
        }
        tapInstalled = true
    }

    private func removeTap() {
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
    }

    /// Audio thread. The frames are copied before the tap reuses the buffer.
    nonisolated private func handle(_ buffer: AVAudioPCMBuffer) {
        guard let channel = buffer.floatChannelData else { return }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        let frames = Array(UnsafeBufferPointer(start: channel[0], count: count))
        let rms = AudioLevel.rms(frames)
        var becameLive = false
        var finished: (samples: [Float], hadSpeech: Bool)?
        var feeding = false
        lock.lock()
        if AudioLevel.isReal(rms) && !sawReal {
            sawReal = true
            becameLive = true
        }
        if !discarding {
            ring.append(frames)
            if turnOpen {
                feeding = true
                utterance.append(contentsOf: frames)
                let step = endpoint.advance(rms: rms, dt: Double(count) / sampleRate)
                if case .finished(let hadSpeech) = step {
                    turnOpen = false
                    finished = (utterance, hadSpeech)
                }
            }
        }
        let recognition = self.request
        lock.unlock()
        if feeding {
            recognition?.append(buffer)
        }
        let level = AudioLevel.meter(rms)
        Task { @MainActor in
            self.inputLevel = self.inputLevel * 0.55 + level * 0.45
            if becameLive {
                self.markLive()
            }
            if let finished {
                await self.completeTurn(samples: finished.samples, hadSpeech: finished.hadSpeech)
            }
        }
    }

    /// Runs the pre-roll through the endpoint. Caller holds `lock`. Nil means the turn stays open.
    private func consumeLocked(_ samples: [Float]) -> Bool? {
        guard !samples.isEmpty else { return nil }
        let chunk = max(1, Int(sampleRate * 0.02))
        var index = 0
        while index < samples.count {
            let end = min(index + chunk, samples.count)
            let slice = Array(samples[index..<end])
            let step = endpoint.advance(rms: AudioLevel.rms(slice), dt: Double(slice.count) / sampleRate)
            if case .finished(let hadSpeech) = step {
                return hadSpeech
            }
            index = end
        }
        return nil
    }

    private func finishLockedTurn(samples: [Float], hadSpeech: Bool) async -> CapturedUtterance {
        await withCheckedContinuation { (wait: CheckedContinuation<CapturedUtterance, Never>) in
            turnWait = wait
            Task { await self.completeTurn(samples: samples, hadSpeech: hadSpeech) }
        }
    }

    private func markLive() {
        isLive = true
        if let pending = liveWait {
            liveTimeout?.cancel()
            liveWait = nil
            pending.resume(returning: true)
        }
    }

    private func completeTurn(samples: [Float], hadSpeech: Bool) async {
        guard let waiter = turnWait else { return }
        turnWait = nil
        request?.endAudio()
        let deadline = Date().addingTimeInterval(0.45)
        while !sawFinal && Date() < deadline {
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
        var apple = HeardSpeech(best: transcript, alternatives: alternatives)
        if apple.best.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let backup = apple.lines.first {
            apple.best = backup
        }
        stopRecognizer()
        let wav = hadSpeech ? PcmAudio.wav16k(from: samples, sampleRate: sampleRate) : Data()
        waiter.resume(returning: CapturedUtterance(wav: wav, apple: apple, hadSpeech: hadSpeech))
    }

    private func startRecognizer(hints: [String]) {
        stopRecognizer()
        guard let recognizer, recognizer.isAvailable else { return }
        let recognition = SFSpeechAudioBufferRecognitionRequest()
        recognition.shouldReportPartialResults = true
        recognition.requiresOnDeviceRecognition = false
        let phrases = Self.hints(hints)
        if !phrases.isEmpty {
            recognition.contextualStrings = phrases
        }
        request = recognition
        task = recognizer.recognitionTask(with: recognition) { [weak self] result, _ in
            guard let result else { return }
            let best = result.bestTranscription.formattedString
            let others = result.transcriptions.map(\.formattedString)
            let final = result.isFinal
            Task { @MainActor in
                self?.transcript = best
                self?.alternatives = others
                if final { self?.sawFinal = true }
            }
        }
    }

    private func feedRecognizer(_ samples: [Float]) {
        guard let request, let format = inputFormat, !samples.isEmpty else { return }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        if let channel = buffer.floatChannelData {
            samples.withUnsafeBufferPointer { source in
                channel[0].update(from: source.baseAddress!, count: samples.count)
            }
        }
        request.append(buffer)
    }

    private func stopRecognizer() {
        task?.cancel()
        task = nil
        request = nil
    }

    private func failLive() {
        sawReal = false
        isLive = false
        inputLevel = 0
        if let pending = liveWait {
            liveTimeout?.cancel()
            liveWait = nil
            pending.resume(returning: false)
        }
    }

    private func observeSession() {
        if interruptionToken == nil {
            interruptionToken = NotificationCenter.default.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: AVAudioSession.sharedInstance(),
                queue: .main
            ) { [weak self] note in
                self?.handleInterruption(note)
            }
        }
        if routeToken == nil {
            routeToken = NotificationCenter.default.addObserver(
                forName: AVAudioSession.routeChangeNotification,
                object: AVAudioSession.sharedInstance(),
                queue: .main
            ) { [weak self] note in
                self?.handleRoute(note)
            }
        }
    }

    private func handleInterruption(_ note: Notification) {
        let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        let type = typeValue.flatMap { AVAudioSession.InterruptionType(rawValue: $0) }
        if type == .began {
            failLive()
            cancelTurn()
            if engine.isRunning { engine.stop() }
            engineRunning = false
            return
        }
        let optionsValue = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
        let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue ?? 0)
        guard options.contains(.shouldResume) else { return }
        HabloAudioSession.conversation()
        do {
            try engine.start()
            engineRunning = true
        } catch {
            failLive()
        }
    }

    private func handleRoute(_ note: Notification) {
        let reasonValue = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
        let reason = reasonValue.flatMap { AVAudioSession.RouteChangeReason(rawValue: $0) }
        let inputs = AVAudioSession.sharedInstance().currentRoute.inputs
        if inputs.isEmpty || reason == .oldDeviceUnavailable {
            failLive()
            cancelTurn()
        }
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

enum MicCue {
    static func ready() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
