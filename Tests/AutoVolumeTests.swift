import AVFoundation
import Testing
import UIKit
@testable import RoomVolume

private let isSimulator = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] != nil

/// Silent. Simulator only, because on a real iPhone it would move the volume.
@MainActor
@Suite(.serialized)
struct AutoVolumeTests {
    /// Its own storage, so tests never touch the user's settings.
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "AutoVolumeTests-\(UUID().uuidString)"))
    }

    @Test(.enabled(if: isSimulator && AVAudioApplication.shared.recordPermission == .granted))
    func turnsBackOnOnlyIfLeftOn() {
        let first = AutoVolume(defaults: defaults)
        first.turnOnIfLeftOn()
        #expect(!first.isOn)
        first.turnOn()

        let reopened = AutoVolume(defaults: defaults)
        reopened.turnOnIfLeftOn()
        #expect(reopened.isOn)
        reopened.turnOff()

        let reopenedAgain = AutoVolume(defaults: defaults)
        reopenedAgain.turnOnIfLeftOn()
        #expect(!reopenedAgain.isOn)
        first.turnOff()
    }

    @Test(.enabled(if: isSimulator && AVAudioApplication.shared.recordPermission == .granted))
    func pausesForACallAndResumes() async throws {
        let auto = AutoVolume(defaults: defaults)
        auto.turnOn()
        try await wait { auto.status == .listening }

        post(.began)
        #expect(auto.status == .interrupted)
        #expect(auto.isOn)
        #expect(auto.summary.title == "Paused" && auto.summary.action == .resume)
        auto.tryAgain()
        try await wait { auto.status == .listening }

        post(.began)
        post(.ended)
        try await wait { auto.status == .listening }

        // iOS does not always announce the end of a call, so opening the app must resume it too.
        post(.began)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try await wait { auto.status == .listening }

        auto.turnOff()
        #expect(auto.status == .off)
    }

    @Test func speakerAndHeadphonesKeepTheirOwnRange() {
        var output = AudioOutput.speaker
        func switchTo(_ new: AudioOutput) {
            output = new
            NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: nil)
        }
        let auto = AutoVolume(defaults: defaults, currentOutput: { output })
        auto.settings.setLoudVolume(0.9)

        switchTo(.headphones)
        #expect(auto.output == .headphones)
        #expect(abs(auto.settings.loudVolume - 0.9) < 0.001, "starts from the speaker's range")
        auto.settings.setLoudVolume(0.5)
        auto.settings.quietNoise = -62
        auto.speed = .fast

        switchTo(.speaker)
        #expect(abs(auto.settings.loudVolume - 0.9) < 0.001)
        #expect(auto.settings.quietNoise == -62, "quiet is about the room, so it is shared")

        output = .headphones
        let reopened = AutoVolume(defaults: defaults, currentOutput: { output })
        #expect(abs(reopened.settings.loudVolume - 0.5) < 0.001)
        #expect(reopened.settings.quietNoise == -62)
        #expect(reopened.speed == .fast)
    }

    @Test func headphonesNeverChangeTheSpeakersRange() {
        var output = AudioOutput.headphones
        let auto = AutoVolume(defaults: defaults, currentOutput: { output })
        auto.settings = VolumeSettings(quietNoise: -62, quietVolume: 0.1, loudVolume: 0.3)

        output = .speaker
        NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: nil)
        #expect(auto.settings == VolumeSettings(quietNoise: -62))
        #expect(AutoVolume(defaults: defaults, currentOutput: { output }).settings == auto.settings)
    }

    @Test(.enabled(if: isSimulator && AVAudioApplication.shared.recordPermission == .granted))
    func staysPausedUntilTheUserResumes() async throws {
        let auto = AutoVolume(defaults: defaults)
        auto.turnOn()
        try await wait { auto.status == .listening }

        NotificationCenter.default.post(name: PauseIntent.requested, object: nil)
        #expect(auto.status == .paused)
        #expect(auto.isOn)
        // Neither opening the app nor the end of a call may switch the mic back on.
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        post(.ended)
        #expect(auto.status == .paused)

        auto.resumeIfPaused()
        try await wait { auto.status == .listening }
        auto.turnOff()
    }

    private func post(_ type: AVAudioSession.InterruptionType) {
        NotificationCenter.default.post(
            name: AVAudioSession.interruptionNotification, object: nil,
            userInfo: [AVAudioSessionInterruptionTypeKey: type.rawValue])
    }

    private func wait(until done: () -> Bool) async throws {
        for _ in 0..<50 where !done() { try await Task.sleep(for: .milliseconds(100)) }
        #expect(done())
    }
}
