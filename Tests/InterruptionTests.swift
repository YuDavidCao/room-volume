import AVFoundation
import Testing
import UIKit
@testable import RoomVolume

private let isSimulator = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] != nil

/// Silent. Simulator only, because on a real iPhone it would move the volume.
@MainActor
struct InterruptionTests {
    @Test(.enabled(if: isSimulator && AVAudioApplication.shared.recordPermission == .granted))
    func pausesForACallAndResumes() async throws {
        let auto = AutoVolume()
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
