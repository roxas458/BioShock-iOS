import Foundation

public enum AudioError: Error, Equatable {
    case malformed, unsupportedFormat, invalidGain, incompatibleStreams, unavailable
}
public struct PCMClip: Equatable, Sendable {
    public let sampleRate: Int
    public let channels: Int
    public let samples: [Float]
    public var frames: Int { samples.count / channels }
    public init(sampleRate: Int, channels: Int, samples: [Float]) throws {
        guard (8_000...96_000).contains(sampleRate), (1...2).contains(channels),
              !samples.isEmpty, samples.count % channels == 0,
              samples.count <= 1_920_000, samples.allSatisfy({ $0.isFinite && abs($0) <= 1 }) else {
            throw AudioError.malformed
        }
        self.sampleRate = sampleRate
        self.channels = channels
        self.samples = samples
    }
}
public enum WAVDecoder {
    // RIFF/WAVE PCM16 only. No compressed or extensible WAV support.
    public static func decode(_ data: Data) throws -> PCMClip {
        guard data.count >= 12, data.count <= 8_388_608 else { throw AudioError.malformed }
        let b = [UInt8](data)
        func u16(_ i: Int) -> Int { Int(b[i]) | Int(b[i+1]) << 8 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i+2) << 16 }
        func tag(_ i: Int) -> String { String(decoding: b[i..<(i+4)], as: UTF8.self) }
        guard tag(0) == "RIFF", tag(8) == "WAVE", u32(4) == b.count - 8 else { throw AudioError.malformed }
        var format: (Int, Int)?
        var payload: Range<Int>?
        var i = 12
        while i < b.count {
            guard b.count - i >= 8 else { throw AudioError.malformed }
            let name = tag(i), size = u32(i+4), start = i+8
            guard size <= b.count - start else { throw AudioError.malformed }
            let end = start + size
            guard size % 2 <= b.count - end else { throw AudioError.malformed }
            if name == "fmt " {
                guard format == nil, size >= 16 else { throw AudioError.malformed }
                let channels = u16(start+2), rate = u32(start+4)
                guard u16(start) == 1, u16(start+14) == 16,
                      (1...2).contains(channels), (8_000...96_000).contains(rate) else { throw AudioError.unsupportedFormat }
                guard u16(start+12) == channels*2, u32(start+8) == rate*channels*2 else { throw AudioError.malformed }
                format = (rate, channels)
            } else if name == "data" {
                guard payload == nil else { throw AudioError.malformed }
                payload = start..<end
            }
            i = end + size % 2
        }
        guard let (rate, channels) = format, let payload, !payload.isEmpty,
              payload.count % (channels*2) == 0, payload.count / 2 <= 1_920_000 else { throw AudioError.malformed }
        var samples = [Float]()
        samples.reserveCapacity(payload.count/2)
        for i in stride(from: payload.lowerBound, to: payload.upperBound, by: 2) {
            samples.append(Float(Int16(bitPattern: UInt16(u16(i)))) / 32768)
        }
        return try PCMClip(sampleRate: rate, channels: channels, samples: samples)
    }
}
public enum PCMMixer {
    public static func mix(_ clips: [PCMClip], gains: [Float], master: Float = 1) throws -> PCMClip {
        guard let first = clips.first, clips.count <= 8, gains.count == clips.count,
              clips.allSatisfy({ $0.sampleRate == first.sampleRate && $0.channels == first.channels }) else { throw AudioError.incompatibleStreams }
        guard master.isFinite, (0...1).contains(master),
              gains.allSatisfy({ $0.isFinite && (0...1).contains($0) }) else { throw AudioError.invalidGain }
        var result = [Float](repeating: 0, count: clips.map { $0.samples.count }.max() ?? 0)
        for (clip, gain) in zip(clips, gains) {
            for i in clip.samples.indices { result[i] += clip.samples[i] * gain }
        }
        for i in result.indices { result[i] = max(-1, min(1, result[i] * master)) }
        return try PCMClip(sampleRate: first.sampleRate, channels: first.channels, samples: result)
    }
}
public enum AudioFixture {
    // Two original, quiet diagnostic tones; not music from the game.
    public static func clips() throws -> [PCMClip] {
        try [440.0, 660.0].map { frequency in
            let rate = 48_000
            let count = rate / 2
            let samples = (0..<count).map { i -> Float in
                let envelope = min(1.0, min(Double(i)/480, Double(count-1-i)/480))
                return Float(0.12 * envelope * sin(2 * Double.pi * frequency * Double(i) / Double(rate)))
            }
            return try PCMClip(sampleRate: rate, channels: 1, samples: samples)
        }
    }
}
public enum MediaHeader: String, Sendable {
    case wave, binkCandidate, ogg, mp4Candidate, unknown
    public static func detect(_ data: Data) -> Self {
        let b = Array(data.prefix(12))
        if b.count >= 12, b[0..<4].elementsEqual([82,73,70,70]), b[8..<12].elementsEqual([87,65,86,69]) { return .wave }
        if b.count >= 4, b[0..<3].elementsEqual([66,73,75]) { return .binkCandidate }
        if b.count >= 4, b[0..<4].elementsEqual([79,103,103,83]) { return .ogg }
        if b.count >= 8, b[4..<8].elementsEqual([102,116,121,112]) { return .mp4Candidate }
        return .unknown
    }
    public static func inventory(store: GameDataStore) throws -> [String: Int] {
        let manifest = try store.verify()
        let vfs = try RuntimeFiles(generation: store.root.appendingPathComponent(manifest.id.uuidString), manifest: manifest)
        let extensions = Set(["wav","bik","bk2","ogg","mp4","m4a","wma","wmv","mp3"])
        var counts: [String: Int] = [:]
        for file in manifest.files where extensions.contains(URL(fileURLWithPath: file.path).pathExtension.lowercased()) {
            let bytes = try vfs.read(path: file.path, offset: 0, count: 12)
            counts[detect(bytes).rawValue, default: 0] += 1
        }
        return counts
    }
}
