import SwiftUI
import PortCore

struct AudioPanel: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var player: NativeAudioPlayer?
    @State private var volume: Double = 0.25
    @State private var report = "Playback has not been tested."
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Original diagnostic tones only")
            Slider(value: $volume, in: 0...1) { Text("Volume") }
                .onChange(of: volume) { value in player?.setVolume(Float(value)) }
            Button("Play audio fixture") {
                do {
                    let mix = try PCMMixer.mix(AudioFixture.clips(), gains: [1, 0.5])
                    let audio = player ?? NativeAudioPlayer()
                    player = audio
                    try audio.play(mix, volume: Float(volume))
                    report = "Scheduled \(mix.frames) frames at \(mix.sampleRate) Hz. Confirm audible output on device."
                } catch { report = "Audio error: \(error)" }
            }.buttonStyle(.borderless)
            Button("Stop") { player?.stop(); report = "Stopped." }.buttonStyle(.borderless)
            Text(report).font(.caption)
        }
        .onDisappear { player?.stop() }
        .onChange(of: scenePhase) { phase in if phase != .active { player?.stop(); report = "Stopped on inactivity." } }
    }
}
