import AVFoundation

/// Where sound comes out. The same volume is far louder in the ears than from the phone, so each has its own range.
enum AudioOutput: String, CaseIterable {
    case speaker, headphones

    /// Bluetooth speakers count as headphones, because iOS does not tell apps which is which.
    static var current: AudioOutput {
        let builtIn: Set<AVAudioSession.Port> = [.builtInSpeaker, .builtInReceiver]
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        return outputs.allSatisfy { builtIn.contains($0.portType) } ? .speaker : .headphones
    }
}
