import Foundation
import Testing
@testable import RoomVolume

struct VolumeTunerTests {
    private let quietRoom: Float = -60
    private let loudRoom: Float = -20

    /// Plays `seconds` of sound into the tuner the way the app does: 10 levels and decisions a second.
    private func run(
        _ tuner: inout VolumeTuner, seconds: Int, reading: Float? = nil, level: (Int, Float) -> Float
    ) {
        for i in 0..<(seconds * 10) {
            tuner.hear(level(i, tuner.volume))
            _ = tuner.nextVolume(reading: reading ?? tuner.volume)
        }
    }

    @Test func followsNoiseUpAndDownWithinTheRange() {
        var tuner = VolumeTuner(settings: .init(), volume: 0.5)
        run(&tuner, seconds: 10) { _, _ in quietRoom }
        #expect(abs(tuner.volume - 0.3) < 0.01)
        run(&tuner, seconds: 10) { _, _ in loudRoom }
        #expect(abs(tuner.volume - 0.7) < 0.01)
        run(&tuner, seconds: 10) { _, _ in quietRoom }
        #expect(abs(tuner.volume - 0.3) < 0.01)
    }

    @Test(arguments: [(-70 as Float, Loudness.quiet), (-50, .quiet), (-40, .moderate), (-30, .loud), (0, .loud)])
    func putsNoiseIntoWords(noise: Float, expected: Loudness) {
        #expect(VolumeSettings().loudness(of: noise) == expected)
    }

    @Test func rangeEndsSnapAndStopBeforeEachOther() {
        var settings = VolumeSettings()
        settings.setQuietVolume(0.42)
        #expect(abs(settings.quietVolume - 0.4) < 0.001)
        settings.setQuietVolume(0.95)
        #expect(abs(settings.quietVolume - 0.6) < 0.001)
        settings.setLoudVolume(-1)
        #expect(abs(settings.loudVolume - 0.7) < 0.001)
        settings.setLoudVolume(3)
        #expect(settings.loudVolume == 1)
        #expect(settings.isValid)
    }

    @Test func resettingNoiseKeepsTheVolumeRange() {
        var settings = VolumeSettings(quietNoise: -60, loudNoise: -30, quietVolume: 0.2, loudVolume: 0.9)
        #expect(settings.hasCustomNoise)
        settings.resetNoise()
        #expect(!settings.hasCustomNoise)
        #expect(settings.quietVolume == 0.2 && settings.loudVolume == 0.9)
    }

    @Test func ignoresShortBangs() {
        var tuner = VolumeTuner(settings: .init(), volume: 0.3)
        run(&tuner, seconds: 10) { i, _ in i % 10 < 3 ? loudRoom : quietRoom }
        #expect(abs(tuner.volume - 0.3) < 0.01)
    }

    @Test func holdsStillWhenNoiseWobbles() {
        var tuner = VolumeTuner(settings: .init(), volume: 0.5)
        run(&tuner, seconds: 10) { _, _ in -40 }
        let settled = tuner.volume
        for i in 0..<100 {
            tuner.hear(i % 2 == 0 ? -41 : -39)
            #expect(tuner.nextVolume(reading: settled) == nil)
        }
    }

    /// The speaker leaks into the mic, so a louder volume looks like more noise. It must not run away.
    @Test func comesBackDownWhileItsOwnSpeakerIsPlaying() {
        func heard(room: Float, volume: Float) -> Float {
            let leak = -45 + 50 * (volume - 0.5)
            return 10 * log10(pow(10, room / 10) + pow(10, leak / 10))
        }
        var tuner = VolumeTuner(settings: .init(), volume: 0.3)
        run(&tuner, seconds: 15) { _, volume in heard(room: loudRoom, volume: volume) }
        #expect(abs(tuner.volume - 0.7) < 0.01)
        run(&tuner, seconds: 30) { _, volume in heard(room: quietRoom, volume: volume) }
        #expect(tuner.volume <= 0.45)
    }

    @Test func reactsAtTheChosenSpeed() {
        func secondsToReachLoud(_ speed: ReactionSpeed) -> Double {
            var tuner = VolumeTuner(settings: .init(), speed: speed, volume: 0.3)
            for _ in 0..<speed.windowSize { tuner.hear(quietRoom) }
            var decisions = 0
            while tuner.volume < 0.69, decisions < 1000 {
                tuner.hear(loudRoom)
                _ = tuner.nextVolume(reading: tuner.volume)
                decisions += 1
            }
            return Double(decisions) / 10
        }
        #expect(secondsToReachLoud(.fast) < 4)
        #expect((5...8).contains(secondsToReachLoud(.normal)))
        #expect((12...16).contains(secondsToReachLoud(.relaxed)))
    }

    @Test func glidesInSmallSteps() {
        var tuner = VolumeTuner(settings: .init(), volume: 0.3)
        var biggestStep: Float = 0
        for _ in 0..<100 {
            tuner.hear(loudRoom)
            let before = tuner.volume
            _ = tuner.nextVolume(reading: before)
            biggestStep = max(biggestStep, abs(tuner.volume - before))
        }
        #expect(abs(tuner.volume - 0.7) < 0.01)
        #expect(biggestStep < 0.011)
    }

    /// iOS may report the volume late, or rounded to 5%. Neither is the user pressing a button, a real press is.
    @Test func tellsButtonPressesFromLateAndRoundedReadings() {
        var tuner = VolumeTuner(settings: .init(), volume: 0.3)
        var late: [Float] = [0.3, 0.3]
        for _ in 0..<100 {
            tuner.hear(loudRoom)
            _ = tuner.nextVolume(reading: (late.removeFirst() * 20).rounded() / 20)
            late.append(tuner.volume)
        }
        #expect(tuner.offset == 0)
        _ = tuner.nextVolume(reading: 0.7 - 0.0625)
        #expect(abs(tuner.offset + 0.0625) < 0.01)
    }

    @Test func keepsTheUsersOwnAdjustment() {
        var tuner = VolumeTuner(settings: .init(), volume: 0.3)
        run(&tuner, seconds: 5) { _, _ in quietRoom }
        _ = tuner.nextVolume(reading: 0.5)
        #expect(abs(tuner.offset - 0.2) < 0.01)
        run(&tuner, seconds: 5) { _, _ in quietRoom }
        #expect(abs(tuner.volume - 0.5) < 0.01)
    }

    @Test func forgetsTheUsersAdjustmentAfterHalfAnHour() {
        var tuner = VolumeTuner(settings: .init(), volume: 0.3)
        run(&tuner, seconds: 5) { _, _ in quietRoom }
        _ = tuner.nextVolume(reading: 0.5)
        run(&tuner, seconds: 29 * 60) { _, _ in quietRoom }
        #expect(abs(tuner.volume - 0.5) < 0.01)
        run(&tuner, seconds: 2 * 60) { _, _ in quietRoom }
        #expect(tuner.offset == 0)
        #expect(abs(tuner.volume - 0.3) < 0.01)
    }

    @Test func countsOnlyTheAdjustmentThatFits() {
        var tuner = VolumeTuner(settings: .init(), volume: 0.7)
        run(&tuner, seconds: 5) { _, _ in loudRoom }
        _ = tuner.nextVolume(reading: 0.8)
        #expect(tuner.offset == 0)

        run(&tuner, seconds: 10) { _, _ in quietRoom }
        _ = tuner.nextVolume(reading: 0.5)
        run(&tuner, seconds: 10) { _, _ in loudRoom }
        _ = tuner.nextVolume(reading: 0.6)
        run(&tuner, seconds: 5) { _, _ in loudRoom }
        #expect(abs(tuner.volume - 0.6) < 0.01, "a press down in a loud room must stick")
    }

    @Test func neverGoesAboveTheMaximum() {
        var tuner = VolumeTuner(settings: .init(), volume: 0.3)
        _ = tuner.nextVolume(reading: 0.9)
        run(&tuner, seconds: 10) { _, _ in loudRoom }
        #expect(tuner.volume <= 0.7 + 0.001)
    }

    @Test func staleReadingInTheBackgroundIsNotAManualChange() {
        var tuner = VolumeTuner(settings: .init(), volume: 0.3)
        run(&tuner, seconds: 10, reading: 0.3) { _, _ in loudRoom }
        #expect(tuner.offset == 0)
        #expect(abs(tuner.volume - 0.7) < 0.01)
    }
}
