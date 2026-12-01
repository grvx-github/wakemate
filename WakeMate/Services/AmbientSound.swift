import AVFoundation

/// Soft brown noise generated in code (no audio assets, no licensing). Optional, off by default.
@MainActor
final class AmbientSoundPlayer {
    private let engine = AVAudioEngine()
    private var node: AVAudioSourceNode?

    private final class NoiseState: @unchecked Sendable { var last: Float = 0 }

    func start(volume: Float = 0.12) {
        guard node == nil else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        let state = NoiseState()
        let source = AVAudioSourceNode { _, _, frames, abl -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(abl)
            for frame in 0..<Int(frames) {
                let white = Float.random(in: -1...1)
                state.last = (state.last + 0.02 * white) / 1.02
                let v = state.last * 3.5 * volume
                for b in buffers { b.mutableData?.assumingMemoryBound(to: Float.self)[frame] = v }
            }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: engine.mainMixerNode.outputFormat(forBus: 0))
        node = source
        try? engine.start()
    }

    func stop() {
        guard let n = node else { return }
        engine.stop()
        engine.detach(n)
        node = nil
    }
}
