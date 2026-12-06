#if canImport(AVFoundation)
import Foundation
import AVFoundation

public enum NativeAudio {
    public static func buffer(_ clip: PCMClip) throws -> AVAudioPCMBuffer {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Double(clip.sampleRate), channels: AVAudioChannelCount(clip.channels)),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(clip.frames)),
              let planes = buffer.floatChannelData else { throw AudioError.unavailable }
        buffer.frameLength = AVAudioFrameCount(clip.frames)
        for c in 0..<clip.channels {
            for i in 0..<clip.frames { planes[c][i] = clip.samples[i * clip.channels + c] }
        }
        return buffer
    }
}

// Single owner on the main thread. Finite buffered playback, not streaming.
@MainActor
public final class NativeAudioPlayer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var attached = false
    public init() {}
    public func play(_ clip: PCMClip, volume: Float) throws {
        guard volume.isFinite, (0...1).contains(volume) else { throw AudioError.invalidGain }
        let buffer = try NativeAudio.buffer(clip)
        stop()
        #if os(iOS)
        try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        try AVAudioSession.sharedInstance().setActive(true)
        #endif
        if !attached { engine.attach(player); attached = true }
        engine.disconnectNodeOutput(player)
        engine.connect(player, to: engine.mainMixerNode, format: buffer.format)
        player.volume = volume
        do {
            try engine.start()
            player.scheduleBuffer(buffer, completionHandler: nil)
            player.play()
        } catch { stop(); throw error }
    }
    public func stop() {
        if attached { player.stop() }
        engine.stop()
        engine.reset()
    }
    public func setVolume(_ value: Float) {
        if value.isFinite { player.volume = max(0, min(1, value)) }
    }
}
#endif
