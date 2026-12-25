import Foundation

/// How noisy the room is, in words a person would use.
enum Loudness: String {
    case quiet = "Quiet"
    case moderate = "Moderate"
    case loud = "Loud"
}

struct VolumeSettings: Codable, Equatable {
    static let minimumNoiseGap: Float = 10
    static let rangeStep: Float = 0.05
    /// Keeps both handles of the range bar reachable: closer than this, one covers the other.
    static let minimumRange: Float = 0.1

    /// Microphone levels in dBFS: 0 is the loudest the mic can report, a silent room is around -60.
    var quietNoise: Float = -55
    var loudNoise: Float = -25
    var quietVolume: Float = 0.3
    var loudVolume: Float = 0.7

    var isValid: Bool { loudNoise - quietNoise >= Self.minimumNoiseGap && quietVolume < loudVolume }

    var hasCustomNoise: Bool {
        let standard = VolumeSettings()
        return quietNoise != standard.quietNoise || loudNoise != standard.loudNoise
    }

    mutating func resetNoise() {
        let standard = VolumeSettings()
        (quietNoise, loudNoise) = (standard.quietNoise, standard.loudNoise)
    }

    /// The two ends stop before each other, so quiet is never louder than loud.
    mutating func setQuietVolume(_ volume: Float) {
        quietVolume = min(Self.snapped(volume), Self.snapped(loudVolume - Self.minimumRange))
    }
    mutating func setLoudVolume(_ volume: Float) {
        loudVolume = max(Self.snapped(volume), Self.snapped(quietVolume + Self.minimumRange))
    }

    private static func snapped(_ volume: Float) -> Float {
        min(max((volume / rangeStep).rounded() * rangeStep, 0), 1)
    }

    /// Where a noise level sits between the user's quiet place (0) and loud place (1).
    func fraction(of noise: Float) -> Float {
        min(max((noise - quietNoise) / (loudNoise - quietNoise), 0), 1)
    }

    func loudness(of noise: Float) -> Loudness {
        switch fraction(of: noise) {
        case ..<(1 / 3): .quiet
        case ..<(2 / 3): .moderate
        default: .loud
        }
    }
}

/// Decides what the volume should be. Pure logic: it never touches the mic or the speaker.
struct VolumeTuner {
    /// Starting to move takes a clear difference, so a wobbling room leaves the volume alone. Once moving, it goes
    /// all the way.
    private static let startDistance: Float = 0.04
    private static let arrivedDistance: Float = 0.005
    /// Wide enough for iOS rounding the volume it reports, narrower than one press of a volume button (0.0625).
    private static let sameVolumeTolerance: Float = 0.03
    private static let minimumLevels = 10
    private static let floorPercentile = 0.2
    private static let rememberedVolumes = 5
    /// Half an hour of decisions, at ten a second.
    static let offsetLifetime = 30 * 60 * 10

    var settings: VolumeSettings
    var speed: ReactionSpeed
    /// How far the user has moved the volume with the buttons, relative to what we picked.
    private(set) var offset: Float = 0
    private var offsetAge = 0
    private(set) var volume: Float
    private var lastReading: Float
    /// What we asked for in the last half second. iOS reports a change a little late.
    private var recentVolumes: [Float] = []
    private var isMoving = false
    private var levels: [Float] = []

    init(settings: VolumeSettings, speed: ReactionSpeed = .normal, volume: Float) {
        self.settings = settings
        self.speed = speed
        self.volume = volume
        lastReading = volume
    }

    /// The quieter moments of the last few seconds, so a door slam or one loud word does not count as a noisy room.
    /// Levels must not include the phone's own speaker: see `NoiseMonitor.hearsOwnSpeaker`.
    var noise: Float? {
        guard levels.count >= Self.minimumLevels else { return nil }
        return levels.sorted()[Int(Double(levels.count) * Self.floorPercentile)]
    }

    mutating func hear(_ level: Float) {
        levels.append(level)
        levels = levels.suffix(speed.windowSize)
    }

    mutating func clearOffset() { offset = 0 }

    /// Call ten times a second. Returns the volume to set now, or nil to leave it alone. `reading` is what iOS reports.
    mutating func nextVolume(reading: Float) -> Float? {
        noteManualChange(reading)
        offsetAge += 1
        if offsetAge > Self.offsetLifetime { clearOffset() }
        defer { recentVolumes = (recentVolumes + [volume]).suffix(Self.rememberedVolumes) }
        guard let target else { return nil }

        let distance = target - volume
        isMoving = abs(distance) >= (isMoving ? Self.arrivedDistance : Self.startDistance)
        guard isMoving else { return nil }
        volume += min(max(distance, -speed.step), speed.step)
        return volume
    }

    private var target: Float? {
        guard let noise else { return nil }
        return min(max(volumeForRoom(noise) + offset, 0), settings.loudVolume)
    }

    private func volumeForRoom(_ noise: Float) -> Float {
        settings.quietVolume + settings.fraction(of: noise) * (settings.loudVolume - settings.quietVolume)
    }

    /// Reacts only when the reading changes, because iOS can report a stale volume in the background.
    private mutating func noteManualChange(_ reading: Float) {
        defer { lastReading = reading }
        guard abs(reading - lastReading) > Self.sameVolumeTolerance,
              !recentVolumes.contains(where: { abs($0 - reading) <= Self.sameVolumeTolerance })
        else { return }
        // Count only what fits under the loud end. The rest is never applied, and would swallow the next press down.
        let headroom = noise.map { settings.loudVolume - volumeForRoom($0) } ?? .infinity
        offset = min(min(offset, headroom) + reading - volume, headroom)
        offsetAge = 0
        volume = reading
        recentVolumes = []
    }
}
