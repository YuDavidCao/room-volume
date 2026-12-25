import AVFoundation
import Testing
import UIKit
@testable import RoomVolume

/// This test is audible, so it only runs when asked for: TEST_RUNNER_PLAY_SOUND=1 xcodebuild test ...
private let maySound = ProcessInfo.processInfo.environment["PLAY_SOUND"] == "1"

/// The phone once took its own music for room noise and kept turning itself up.
/// Needs a real iPhone from 2024 on, with the microphone already allowed. Plays about two seconds of sound.
@MainActor
struct OwnSoundTests {
    /// The bug raised the level by about 30 dB. Working cancellation leaves at most about 10.
    private static let allowedRise: Float = 15

    @Test(.enabled(if: maySound)) func doesNotHearItsOwnSpeaker() async throws {
        let window = try #require(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.windows.first)
        let volume = SystemVolume()
        window.addSubview(volume.view)
        defer { volume.view.removeFromSuperview() }
        let player = try AVAudioPlayer(data: Self.chordWAV())
        player.numberOfLoops = -1

        let monitor = NoiseMonitor()
        let levels = try await monitor.start()
        try await Task.sleep(for: .seconds(1))
        let original = volume.current
        volume.set(0.4)
        let quiet = await Self.typicalLevel(levels)
        #expect(player.play())
        let playing = await Self.typicalLevel(levels)
        player.stop()
        volume.set(original)
        try await Task.sleep(for: .seconds(1))
        #expect(!monitor.hearsOwnSpeaker)
        monitor.stop()

        #expect(playing - quiet < Self.allowedRise, "quiet \(quiet), playing \(playing)")
    }

    /// Median of one second, after skipping what was buffered or was still settling.
    private static func typicalLevel(_ levels: AsyncStream<Float>) async -> Float {
        let skipped = 12, wanted = 10
        var heard: [Float] = []
        for await level in levels {
            heard.append(level)
            if heard.count == skipped + wanted { break }
        }
        let settled = heard.dropFirst(skipped).sorted()
        return settled.isEmpty ? .nan : settled[settled.count / 2]
    }

    /// One second of a steady chord: no gaps, so it is as easy as possible to mistake for noise.
    private static func chordWAV() -> Data {
        let rate = 44_100
        let notes = [220.0, 277, 330, 440, 659, 1319]
        let samples = (0..<rate).map { i -> Int16 in
            let time = 2 * Double.pi * Double(i) / Double(rate)
            let sum = notes.reduce(0.0) { $0 + sin($1 * time) }
            return Int16(sum / Double(notes.count) * 14_000)
        }
        func bytes<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        let size = UInt32(samples.count * 2)
        var wav = Data("RIFF".utf8)
        wav += bytes(36 + size)
        wav += Data("WAVEfmt ".utf8)
        wav += bytes(UInt32(16)) + bytes(UInt16(1)) + bytes(UInt16(1))
        wav += bytes(UInt32(rate)) + bytes(UInt32(rate * 2)) + bytes(UInt16(2)) + bytes(UInt16(16))
        wav += Data("data".utf8) + bytes(size)
        for sample in samples { wav += bytes(sample) }
        return wav
    }
}
