import Foundation

/// Last `capacity` samples, oldest first on snapshot. The lesson keeps ~1.5s so the start of a word is not lost.
struct AudioRingBuffer: Equatable {
    private var storage: [Float]
    private var next = 0
    private var filled = 0

    init(capacity: Int) {
        storage = Array(repeating: 0, count: max(1, capacity))
    }

    var count: Int { filled }

    mutating func append(_ frames: [Float]) {
        guard !frames.isEmpty else { return }
        for sample in frames {
            storage[next] = sample
            next = (next + 1) % storage.count
            if filled < storage.count { filled += 1 }
        }
    }

    func snapshot() -> [Float] {
        guard filled > 0 else { return [] }
        let start = (next - filled + storage.count) % storage.count
        if start + filled <= storage.count {
            return Array(storage[start..<(start + filled)])
        }
        let head = storage.count - start
        return Array(storage[start...]) + Array(storage[..<(filled - head)])
    }

    mutating func clear() {
        next = 0
        filled = 0
    }
}

enum AudioLevel {
    /// Digital silence is not a live mic. Room tone on a real input sits above this.
    static let realRMS: Float = 0.00015

    static func rms(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        var sum: Float = 0
        for sample in samples {
            sum += sample * sample
        }
        return (sum / Float(samples.count)).squareRoot()
    }

    static func isReal(_ rms: Float) -> Bool {
        rms >= realRMS
    }

    static func meter(_ rms: Float) -> Float {
        min(1, max(0, rms / 0.12))
    }
}

/// Ends a turn from loudness, not from whatever the recognizer printed.
struct SpeechEndpoint: Equatable {
    var onsetRMS: Float = 0.02
    var releaseRMS: Float = 0.012
    var silenceNeeded: TimeInterval = 0.9
    var maxDuration: TimeInterval = 8
    var emptyAfter: TimeInterval?

    init(
        onsetRMS: Float = 0.02,
        releaseRMS: Float = 0.012,
        silenceNeeded: TimeInterval = 0.9,
        maxDuration: TimeInterval = 8,
        emptyAfter: TimeInterval? = nil
    ) {
        self.onsetRMS = onsetRMS
        self.releaseRMS = releaseRMS
        self.silenceNeeded = silenceNeeded
        self.maxDuration = maxDuration
        self.emptyAfter = emptyAfter
    }

    private(set) var elapsed: TimeInterval = 0
    private(set) var heardSpeech = false
    private var silenceRun: TimeInterval = 0

    enum Step: Equatable {
        case listening
        case speaking
        case finished(hadSpeech: Bool)
    }

    mutating func advance(rms: Float, dt: TimeInterval) -> Step {
        let slice = max(0, dt)
        elapsed += slice
        if !heardSpeech {
            if rms >= onsetRMS {
                heardSpeech = true
                silenceRun = 0
                return .speaking
            }
            if let emptyAfter, elapsed >= emptyAfter {
                return .finished(hadSpeech: false)
            }
            if elapsed >= maxDuration {
                return .finished(hadSpeech: false)
            }
            return .listening
        }
        if rms < releaseRMS {
            silenceRun += slice
        } else {
            silenceRun = 0
        }
        if silenceRun >= silenceNeeded || elapsed >= maxDuration {
            return .finished(hadSpeech: true)
        }
        return .speaking
    }
}

enum PcmAudio {
    static let transcriptionRate = 16_000.0

    static func resample(_ input: [Float], from inputRate: Double, to outputRate: Double) -> [Float] {
        guard !input.isEmpty else { return [] }
        guard inputRate > 0, outputRate > 0 else { return input }
        if abs(inputRate - outputRate) < 1 { return input }
        let outCount = max(1, Int((Double(input.count) * outputRate / inputRate).rounded(.down)))
        var output = [Float]()
        output.reserveCapacity(outCount)
        let scale = inputRate / outputRate
        for index in 0..<outCount {
            let position = Double(index) * scale
            let left = Int(position)
            let fraction = Float(position - Double(left))
            let a = input[min(left, input.count - 1)]
            let b = input[min(left + 1, input.count - 1)]
            output.append(a + (b - a) * fraction)
        }
        return output
    }

    static func wav16k(from samples: [Float], sampleRate: Double) -> Data {
        let audio = resample(samples, from: sampleRate, to: transcriptionRate)
        var bytes = Data()
        let dataLength = audio.count * 2
        let chunkSize = 36 + dataLength
        bytes.append(contentsOf: [0x52, 0x49, 0x46, 0x46])
        bytes.appendLE(UInt32(chunkSize))
        bytes.append(contentsOf: [0x57, 0x41, 0x56, 0x45])
        bytes.append(contentsOf: [0x66, 0x6d, 0x74, 0x20])
        bytes.appendLE(UInt32(16))
        bytes.appendLE(UInt16(1))
        bytes.appendLE(UInt16(1))
        bytes.appendLE(UInt32(transcriptionRate))
        bytes.appendLE(UInt32(transcriptionRate * 2))
        bytes.appendLE(UInt16(2))
        bytes.appendLE(UInt16(16))
        bytes.append(contentsOf: [0x64, 0x61, 0x74, 0x61])
        bytes.appendLE(UInt32(dataLength))
        for sample in audio {
            let clamped = max(-1, min(1, sample))
            let value = Int16(clamped * (clamped < 0 ? 32768 : 32767))
            bytes.appendLE(UInt16(bitPattern: value))
        }
        return bytes
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
}
