import AVFoundation
import Observation
import UIKit

@Observable @MainActor
final class AutoVolume {
    enum Status: Equatable {
        case off, starting, listening, interrupted
        /// The user paused it. Unlike an interruption, only the user resumes it.
        case paused
        case failed(NoiseMonitorError)
    }

    private static let settingsKeys: [AudioOutput: String] = [.speaker: "settings", .headphones: "settings.headphones"]
    private static let wasOnKey = "wasOn"
    private static let speedKey = "speed"
    // Decisions come ten times a second, one for each level from the mic.
    /// Three seconds of iOS reporting a different volume from the one we set.
    private static let ignoredDecisionLimit = 30
    /// Three seconds. iOS's "another app is playing" answer flickers, so one "no" is not enough.
    private static let silentDecisionsNeeded = 30
    /// About a second. Each output has its own system volume, and iOS takes a moment to report the new one.
    private static let settlingDecisionsAfterSwitch = 12
    private static let confirmTolerance: Float = 0.04

    private(set) var status = Status.off
    private(set) var noise: Float?
    private(set) var volume: Float = 0
    private(set) var offset: Float = 0
    private(set) var isVolumeIgnored = false
    /// The phone is playing and would mistake its own sound for noise, so the volume stays where it is.
    private(set) var isHolding = false

    /// The settings for the output in use.
    var settings: VolumeSettings {
        didSet {
            tuner?.settings = settings
            saveSettings()
        }
    }
    private(set) var output: AudioOutput
    var speed: ReactionSpeed {
        didSet {
            tuner?.speed = speed
            defaults.set(speed.rawValue, forKey: Self.speedKey)
        }
    }

    let systemVolume = SystemVolume()
    private let defaults: UserDefaults
    private let currentOutput: () -> AudioOutput
    private let monitor = NoiseMonitor()
    private let liveStatus = LiveStatus()
    private var tuner: VolumeTuner?
    private var listening: Task<Void, Never>?
    private var ignoredDecisions = 0
    private var silentDecisions = 0
    private var settlingDecisions = 0
    /// False until the mic has worked once since the user turned this on.
    private var hasListened = false

    var isOn: Bool {
        switch status {
        case .starting, .listening, .interrupted, .paused: true
        case .off, .failed: false
        }
    }

    init(defaults: UserDefaults = .standard, currentOutput: @escaping () -> AudioOutput = { .current }) {
        self.defaults = defaults
        self.currentOutput = currentOutput
        let output = currentOutput()
        self.output = output
        settings = Self.savedSettings(for: output, in: defaults)
            ?? Self.savedSettings(for: .speaker, in: defaults) ?? VolumeSettings()
        speed = defaults.string(forKey: Self.speedKey).flatMap(ReactionSpeed.init) ?? .normal
        observeAudioSession()
    }

    private static func savedSettings(for output: AudioOutput, in defaults: UserDefaults) -> VolumeSettings? {
        guard let key = settingsKeys[output], let data = defaults.data(forKey: key),
              let saved = try? JSONDecoder().decode(VolumeSettings.self, from: data), saved.isValid
        else { return nil }
        return saved
    }

    private func saveSettings() {
        for (output, key) in Self.settingsKeys {
            var saved = settings
            if output != self.output {
                // The range stays theirs, but what counts as quiet and loud is about the room, so it is shared.
                guard let theirs = Self.savedSettings(for: output, in: defaults)
                    ?? (output == .speaker ? VolumeSettings() : nil) else { continue }
                (saved.quietVolume, saved.loudVolume) = (theirs.quietVolume, theirs.loudVolume)
            }
            if let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: key) }
        }
    }

    private func switchOutput() {
        let new = currentOutput()
        guard new != output else { return }
        output = new
        // The first time with headphones, start from the range of the speaker.
        settings = Self.savedSettings(for: new, in: defaults) ?? settings
        tuner = nil
        noise = nil
        offset = 0
        settlingDecisions = Self.settlingDecisionsAfterSwitch
    }

    /// iOS only lets an app start the mic while it is open, so this runs when the app opens.
    func turnOnIfLeftOn() {
        if defaults.bool(forKey: Self.wasOnKey) { turnOn() }
    }

    func turnOn() {
        guard !isOn else { return }
        defaults.set(true, forKey: Self.wasOnKey)
        hasListened = false
        tuner = nil
        offset = 0
        listen()
    }

    func turnOff() {
        defaults.set(false, forKey: Self.wasOnKey)
        stopListening()
        status = .off
        liveStatus.end()
        releaseAudio()
    }

    func pause() {
        guard isOn else { return }
        stopListening()
        // The volume may change while paused, so start fresh afterwards.
        hasListened = false
        tuner = nil
        offset = 0
        status = .paused
        showLiveStatus(now: true)
        releaseAudio()
    }

    func resumeIfPaused() {
        if status == .paused { listen() }
    }

    private func releaseAudio() {
        // Lets other apps go back to their normal audio setup; failing here changes nothing for the user.
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func tryAgain() {
        // Start over from the volume iOS reports, or the app would think it is already where it should be.
        if isVolumeIgnored { tuner = nil }
        if isOn { listen() } else { turnOn() }
    }

    func clearOffset() {
        tuner?.clearOffset()
        offset = 0
    }

    private func listen() {
        stopListening()
        status = .starting
        listening = Task {
            do {
                let levels = try await monitor.start()
                guard !Task.isCancelled else { return monitor.stop() }
                hasListened = true
                // iOS may not report outputs that changed while the app was not listening.
                switchOutput()
                status = .listening
                for await level in levels {
                    if !isHolding { tuner?.hear(level) }
                    decide()
                }
            } catch {
                guard !Task.isCancelled else { return }
                stopListening()
                // After a call iOS may refuse the mic until the app is opened again, so stay on and retry then.
                let reason = error as? NoiseMonitorError ?? .noMicrophone
                status = !hasListened ? .failed(reason) : .interrupted
                if isOn { showLiveStatus(now: true) } else { liveStatus.end() }
            }
        }
    }

    private func stopListening() {
        listening?.cancel()
        listening = nil
        monitor.stop()
        noise = nil
        ignoredDecisions = 0
        isVolumeIgnored = false
        isHolding = false
        silentDecisions = Self.silentDecisionsNeeded
    }

    private func decide() {
        silentDecisions = monitor.hearsOwnSpeaker ? 0 : silentDecisions + 1
        isHolding = silentDecisions < Self.silentDecisionsNeeded
        guard settlingDecisions == 0 else {
            settlingDecisions -= 1
            return
        }
        var next = tuner ?? VolumeTuner(settings: settings, speed: speed, volume: systemVolume.current)
        let reading = systemVolume.current
        let command = next.nextVolume(reading: reading)
        tuner = next
        noise = next.noise
        volume = next.volume
        offset = next.offset
        if let command { systemVolume.set(command) }
        checkVolumeIsObeyed(reading: reading)
        showLiveStatus()
    }

    private func showLiveStatus(now: Bool = false) {
        let isPaused = status == .paused || status == .interrupted
        liveStatus.show(.init(title: summary.title, volume: systemVolume.current, isPaused: isPaused), now: now)
    }

    /// Only in the foreground: iOS can report an old volume to apps in the background.
    private func checkVolumeIsObeyed(reading: Float) {
        guard UIApplication.shared.applicationState == .active else { return }
        ignoredDecisions = abs(reading - volume) > Self.confirmTolerance ? ignoredDecisions + 1 : 0
        isVolumeIgnored = ignoredDecisions >= Self.ignoredDecisionLimit
    }

    private func observeAudioSession() {
        let center = NotificationCenter.default
        // AutoVolume lives as long as the app, so these observers are never removed.
        _ = center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionType.init)
            MainActor.assumeIsolated { self?.handleInterruption(type) }
        }
        _ = center.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.appBecameActive() }
        }
        _ = center.addObserver(forName: PauseIntent.requested, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }
        }
        _ = center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.switchOutput() }
        }
        for name in [Notification.Name.AVAudioEngineConfigurationChange, AVAudioSession.mediaServicesWereResetNotification] {
            _ = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.restartIfStopped() }
            }
        }
    }

    private func appBecameActive() {
        if status == .interrupted { listen() }
        // Only an open app may put the Lock Screen status back after it was swiped away.
        if status == .listening { showLiveStatus(now: true) }
    }

    private func handleInterruption(_ type: AVAudioSession.InterruptionType?) {
        guard isOn, status != .paused else { return }
        if type == .began {
            stopListening()
            status = .interrupted
            showLiveStatus(now: true)
        } else {
            listen()
        }
    }

    /// iOS stops the mic when headphones connect or disconnect.
    private func restartIfStopped() {
        guard status == .listening, !monitor.isRunning else { return }
        listen()
    }
}
