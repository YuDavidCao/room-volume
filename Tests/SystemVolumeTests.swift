import AVFoundation
import Testing
import UIKit
@testable import RoomVolume

private let isSimulator = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] != nil

/// Checks the unsupported part on a real iPhone. The simulator has no system volume to move.
@MainActor
struct SystemVolumeTests {
    @Test(.enabled(if: !isSimulator)) func movesTheRealSystemVolume() async throws {
        // iOS only keeps outputVolume up to date while the app has an active audio session.
        try AVAudioSession.sharedInstance().setCategory(.playAndRecord, options: [.mixWithOthers, .defaultToSpeaker])
        try AVAudioSession.sharedInstance().setActive(true)
        let volume = SystemVolume()
        let window = try #require(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.windows.first)
        window.addSubview(volume.view)
        defer { volume.view.removeFromSuperview() }
        try await Task.sleep(for: .seconds(1))
        #expect(volume.isControllable)

        let original = volume.current
        for wanted: Float in [0.2, 0.35, original] {
            volume.set(wanted)
            try await Task.sleep(for: .seconds(1))
            #expect(abs(volume.current - wanted) < 0.04)
        }
    }
}
