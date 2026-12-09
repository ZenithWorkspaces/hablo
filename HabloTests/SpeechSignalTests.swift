import XCTest
@testable import Hablo

final class SpeechSignalTests: XCTestCase {
    func testRingBufferKeepsTheLatestPreRoll() {
        var ring = AudioRingBuffer(capacity: 4)
        ring.append([1, 2, 3])
        XCTAssertEqual(ring.snapshot(), [1, 2, 3])
        ring.append([4, 5])
        XCTAssertEqual(ring.snapshot(), [2, 3, 4, 5])
        ring.clear()
        XCTAssertEqual(ring.snapshot(), [])
        ring.append([9])
        XCTAssertEqual(ring.snapshot(), [9])
    }

    func testEndpointWaitsForEnergyThenSilence() {
        var endpoint = SpeechEndpoint(
            onsetRMS: 0.02,
            releaseRMS: 0.01,
            silenceNeeded: 0.9,
            maxDuration: 8,
            emptyAfter: nil
        )
        XCTAssertEqual(endpoint.advance(rms: 0.001, dt: 0.4), .listening)
        XCTAssertEqual(endpoint.advance(rms: 0.05, dt: 0.2), .speaking)
        XCTAssertEqual(endpoint.advance(rms: 0.04, dt: 0.3), .speaking)
        XCTAssertEqual(endpoint.advance(rms: 0.001, dt: 0.5), .speaking)
        XCTAssertEqual(endpoint.advance(rms: 0.001, dt: 0.5), .finished(hadSpeech: true))
    }

    func testEndpointNoOnsetIsNotAnAnswer() {
        var endpoint = SpeechEndpoint(
            onsetRMS: 0.02,
            releaseRMS: 0.01,
            silenceNeeded: 0.9,
            maxDuration: 8,
            emptyAfter: 2.8
        )
        XCTAssertEqual(endpoint.advance(rms: 0.001, dt: 2.0), .listening)
        XCTAssertEqual(endpoint.advance(rms: 0.001, dt: 0.8), .finished(hadSpeech: false))
    }

    func testEndpointCapsALongUtterance() {
        var endpoint = SpeechEndpoint(
            onsetRMS: 0.02,
            releaseRMS: 0.01,
            silenceNeeded: 0.9,
            maxDuration: 8,
            emptyAfter: nil
        )
        XCTAssertEqual(endpoint.advance(rms: 0.05, dt: 0.2), .speaking)
        XCTAssertEqual(endpoint.advance(rms: 0.05, dt: 7.9), .finished(hadSpeech: true))
    }

    func testWavIs16kMono() {
        let tone = (0..<48).map { index in sin(Float(index) / 4) }
        let wav = PcmAudio.wav16k(from: tone, sampleRate: 48_000)
        XCTAssertEqual(Array(wav.prefix(4)), Array("RIFF".utf8))
        XCTAssertGreaterThan(wav.count, 44)
        let resampled = PcmAudio.resample([0, 1], from: 2, to: 4)
        XCTAssertEqual(resampled.count, 4)
    }
}
