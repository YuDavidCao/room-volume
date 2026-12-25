import MediaPlayer
import SwiftUI

struct ContentView: View {
    @Bindable var autoVolume: AutoVolume

    var body: some View {
        NavigationStack {
            Form {
                LiveSection(autoVolume: autoVolume)
                PlaceSection(
                    title: "In a quiet place", volume: $autoVolume.settings.quietVolume,
                    noise: autoVolume.noise,
                    canSave: { with(\.quietNoise, $0).isValid },
                    save: { autoVolume.settings = with(\.quietNoise, $0) })
                PlaceSection(
                    title: "In a loud place", volume: $autoVolume.settings.loudVolume,
                    noise: autoVolume.noise,
                    canSave: { with(\.loudNoise, $0).isValid },
                    save: { autoVolume.settings = with(\.loudNoise, $0) })
                Section {
                } footer: {
                    Text("Volume never goes above \(autoVolume.settings.maximumVolume.percent). Keep the app open in the background: swiping it away stops it. Sound is only measured, never recorded.")
                }
            }
            .navigationTitle("Room Volume")
        }
        .background(HiddenVolumeView(view: autoVolume.systemVolume.view))
    }

    private func with(_ level: WritableKeyPath<VolumeSettings, Float>, _ noise: Float) -> VolumeSettings {
        var copy = autoVolume.settings
        copy[keyPath: level] = noise
        return copy
    }
}

private struct LiveSection: View {
    let autoVolume: AutoVolume
    /// Range shown by the noise bar, in dBFS.
    private static let noiseRange: ClosedRange<Float> = -70...0

    var body: some View {
        Section {
            Toggle("Match volume to the room", isOn: Binding(
                get: { autoVolume.isOn },
                set: { $0 ? autoVolume.turnOn() : autoVolume.turnOff() }))
            .font(.headline)

            if let noise = autoVolume.noise {
                LevelRow(title: "Room noise", symbol: "ear", value: Self.fraction(noise))
                LevelRow(title: "Volume", symbol: "speaker.wave.2", value: autoVolume.volume)
            }
            if abs(autoVolume.offset) >= VolumeTuner.step / 2 {
                LabeledContent("Your adjustment", value: autoVolume.offset.signedPercent)
                Button("Clear my adjustment", action: autoVolume.clearOffset)
            }
        } footer: {
            if let message { Text(message).foregroundStyle(isProblem ? .red : .secondary) }
        }
    }

    private var isProblem: Bool {
        if case .failed = autoVolume.status { return true }
        return autoVolume.isOn && (autoVolume.isVolumeIgnored || !autoVolume.systemVolume.isControllable)
    }

    private var message: String? {
        switch autoVolume.status {
        case .failed(let reason): reason
        case .interrupted: "Paused because a call or another app took the microphone. Opening this app resumes it."
        case .starting: "Starting the microphone…"
        case .off: "Turn this on, then play something in any app."
        case .listening where !autoVolume.systemVolume.isControllable:
            "This device has no volume control the app can move."
        case .listening where autoVolume.isVolumeIgnored:
            "iOS is not accepting volume changes from this app right now."
        case .listening where autoVolume.isHolding:
            "This iPhone can't separate its own sound from the room, so the volume only adjusts while nothing is playing."
        case .listening: "Use the volume buttons any time. Your change is kept and added on top."
        }
    }

    private static func fraction(_ noise: Float) -> Float {
        min(max((noise - noiseRange.lowerBound) / (noiseRange.upperBound - noiseRange.lowerBound), 0), 1)
    }
}

private struct LevelRow: View {
    let title: String
    let symbol: String
    let value: Float

    var body: some View {
        VStack(alignment: .leading) {
            LabeledContent { Text(value.percent).monospacedDigit() } label: { Label(title, systemImage: symbol) }
            ProgressView(value: value).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .animation(.default, value: value)
    }
}

private struct PlaceSection: View {
    let title: String
    @Binding var volume: Float
    let noise: Float?
    let canSave: (Float) -> Bool
    let save: (Float) -> Void

    var body: some View {
        Section(title) {
            LabeledContent("Volume", value: volume.percent)
            Slider(value: $volume, in: 0...1, step: VolumeTuner.step) { Text("Volume, \(title.lowercased())") }
            Button("Use the noise around me now") { if let noise { save(noise) } }
                .disabled(!(noise.map(canSave) ?? false))
        }
    }
}

private struct HiddenVolumeView: UIViewRepresentable {
    let view: MPVolumeView

    func makeUIView(context: Context) -> MPVolumeView {
        // Nearly invisible rather than hidden: iOS shows its own pop-up if the view is hidden.
        view.alpha = 0.001
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ view: MPVolumeView, context: Context) {}
}

private extension Float {
    var percent: String { Double(self).formatted(.percent.precision(.fractionLength(0))) }
    var signedPercent: String {
        Double(self).formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always()))
    }
}
