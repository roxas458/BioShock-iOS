import Foundation
import XCTest
@testable import PortCore
#if canImport(AVFoundation)
import AVFoundation
#endif

final class AudioCompatibilityTests: XCTestCase {
    private func wave() -> Data {
        // Mono 8kHz, two signed PCM16 samples: -32768 and 16384.
        Data([82,73,70,70,40,0,0,0,87,65,86,69,
              102,109,116,32,16,0,0,0,1,0,1,0,64,31,0,0,128,62,0,0,2,0,16,0,
              100,97,116,97,4,0,0,0,0,128,0,64])
    }
    func testPCM16() throws {
        let c = try WAVDecoder.decode(wave())
        XCTAssertEqual(c.sampleRate, 8000)
        XCTAssertEqual(c.frames, 2)
        XCTAssertEqual(c.samples, [-1,0.5])
    }
    func testTruncation() { XCTAssertThrowsError(try WAVDecoder.decode(Data(wave().dropLast()))) }
    func testUnsupportedCodec() {
        var d = wave(); d[20] = 3
        XCTAssertThrowsError(try WAVDecoder.decode(d))
    }
    func testBadAlignment() {
        var d = wave(); d[32] = 1
        XCTAssertThrowsError(try WAVDecoder.decode(d))
    }
    func testInvalidPCM() {
        XCTAssertThrowsError(try PCMClip(sampleRate: 48000, channels: 1, samples: [.nan]))
        XCTAssertThrowsError(try PCMClip(sampleRate: 48000, channels: 2, samples: [0]))
    }
    func testMixClippingAndTail() throws {
        let a = try PCMClip(sampleRate: 48000, channels: 1, samples: [0.8,0.2])
        let b = try PCMClip(sampleRate: 48000, channels: 1, samples: [0.8])
        XCTAssertEqual(try PCMMixer.mix([a,b], gains: [1,1]).samples, [1,0.2])
        XCTAssertEqual(try PCMMixer.mix([a], gains: [1], master: 0).samples, [0,0])
    }
    func testInvalidGain() throws {
        let a = try AudioFixture.clips()[0]
        XCTAssertThrowsError(try PCMMixer.mix([a], gains: [.nan]))
    }
    func testRateMismatch() throws {
        let a = try PCMClip(sampleRate: 8000, channels: 1, samples: [0])
        let b = try PCMClip(sampleRate: 48000, channels: 1, samples: [0])
        XCTAssertThrowsError(try PCMMixer.mix([a,b], gains: [1,1]))
    }
    func testFixture() throws {
        let clips = try AudioFixture.clips()
        let mix = try PCMMixer.mix(clips, gains: [1,1])
        XCTAssertEqual(mix.frames, 24000)
        XCTAssertTrue(mix.samples.allSatisfy { abs($0) <= 0.25 })
        XCTAssertEqual(mix.samples.first, 0)
        XCTAssertEqual(mix.samples.last, 0)
    }
    func testMediaSignatures() {
        XCTAssertEqual(MediaHeader.detect(wave()), .wave)
        XCTAssertEqual(MediaHeader.detect(Data([66,73,75,105])), .binkCandidate)
        XCTAssertEqual(MediaHeader.detect(Data([79,103,103,83])), .ogg)
        XCTAssertEqual(MediaHeader.detect(Data([0,0,0,12,102,116,121,112])), .mp4Candidate)
        XCTAssertEqual(MediaHeader.detect(Data([66,73,75])), .unknown)
    }
    #if canImport(AVFoundation)
    func testNativeStereoBuffer() throws {
        let c = try PCMClip(sampleRate: 48000, channels: 2, samples: [0.25,-0.5,0.5,-0.25])
        let b = try NativeAudio.buffer(c)
        XCTAssertEqual(b.frameLength, 2)
        XCTAssertEqual(b.floatChannelData?[0][1], 0.5)
        XCTAssertEqual(b.floatChannelData?[1][0], -0.5)
    }
    #endif
}
