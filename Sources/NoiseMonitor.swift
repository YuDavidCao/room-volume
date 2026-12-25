import Accelerate
import AVFoundation

enum NoiseMonitorError: LocalizedError {
    case microphoneDenied
    case noMicrophone

    var errorDescription: String? {
        switch self {
        case .microphoneDenied: "Room Volume needs the microphone. Turn it on in Settings > Apps > Room Volume."
        case .noMicrophone: "No microphone is available right now. Another app may be using it."
        }
    }
}

/// Streams how loud the room is, about ten times a second. Audio is measured and dropped, never stored.
@MainActor
final class NoiseMonitor {
    private static let levelsPerSecond = 10.0
    private static let bufferedLevels = 30
    private var engine: AVAudioEngine?
    private var isConfigured = false

    var isRunning: Bool { engine?.isRunning ?? false }

    /// True when the phone's speaker is playing and iOS is not removing that sound from the mic (iPhones before 2024).
    /// Levels are useless then: the speaker sits next to the mic and reads about 30 dB louder than a quiet room.
    // shortcut: Bluetooth and AirPlay speakers count as headphones, iOS cannot tell them apart; handle if people use them
    var hearsOwnSpeaker: Bool {
        let session = AVAudioSession.sharedInstance()
        if #available(iOS 18.2, *), session.isEchoCancelledInputEnabled { return false }
        return session.isOtherAudioPlaying
            && session.currentRoute.outputs.contains { $0.portType == .builtInSpeaker }
    }

    func start() async throws -> AsyncStream<Float> {
        guard await AVAudioApplication.requestRecordPermission() else { throw NoiseMonitorError.microphoneDenied }
        stop()

        let session = AVAudioSession.sharedInstance()
        // Once is enough, and iOS refuses to set the category again while the app is in the background.
        // The category check catches a reset of iOS's audio system, which forgets all of this.
        if !isConfigured || session.category != .playAndRecord { try configure(session) }
        try session.setActive(true)
        if let mic = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try session.setPreferredInput(mic)
        }

        let engine = AVAudioEngine()
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw NoiseMonitorError.noMicrophone }

        let (levels, continuation) = AsyncStream.makeStream(
            of: Float.self, bufferingPolicy: .bufferingNewest(Self.bufferedLevels))
        engine.inputNode.installTap(
            onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / Self.levelsPerSecond), format: format,
            block: Self.measure(into: continuation))
        engine.prepare()
        try engine.start()
        self.engine = engine
        return levels
    }

    private func configure(_ session: AVAudioSession) throws {
        // mixWithOthers keeps Spotify or YouTube playing; defaultToSpeaker stops iOS moving them to the earpiece.
        try session.setCategory(
            .playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        // Takes the phone's own speaker out of the mic signal, whichever app is playing.
        // If iOS refuses, `hearsOwnSpeaker` stays true and the volume is held.
        if #available(iOS 18.2, *), session.isEchoCancelledInputAvailable {
            try? session.setPrefersEchoCancelledInput(true)
        }
        isConfigured = true
    }

    func stop() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    /// Built outside the main actor because the tap runs on an audio thread.
    private nonisolated static func measure(into levels: AsyncStream<Float>.Continuation) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            let rms = vDSP.rootMeanSquare(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)))
            levels.yield(20 * log10(max(rms, 1e-6)))
        }
    }
}
