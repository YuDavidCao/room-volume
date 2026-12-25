import AVFoundation
import MediaPlayer

/// iOS has no public call that sets the system volume. This moves the slider inside Apple's own volume view,
/// which is unsupported: an iOS update can break it, so `AutoVolume` checks that changes really happen.
@MainActor
final class SystemVolume {
    /// Must be on screen, or iOS shows its volume pop-up on every change.
    let view = MPVolumeView(frame: .zero)

    private var slider: UISlider? { view.subviews.compactMap { $0 as? UISlider }.first }

    var isControllable: Bool { slider != nil }
    var current: Float { AVAudioSession.sharedInstance().outputVolume }

    func set(_ volume: Float) {
        guard let slider else { return }
        slider.value = volume
        slider.sendActions(for: .valueChanged)
    }
}
