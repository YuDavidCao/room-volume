import MediaPlayer
import SwiftUI

struct ContentView: View {
    @Bindable var autoVolume: AutoVolume

    var body: some View {
        NavigationStack {
            Form {
                LiveSection(autoVolume: autoVolume)
                Section("Volume range") {
                    VolumeRangeBar(settings: $autoVolume.settings, now: autoVolume.isOn ? autoVolume.volume : nil)
                    noiseButton("Use this noise as quiet", \.quietNoise)
                    noiseButton("Use this noise as loud", \.loudNoise)
                }
                Section {
                } footer: {
                    Text("Volume never goes above \(autoVolume.settings.loudVolume.percent). Keep the app open in the background: swiping it away stops it. Sound is only measured, never recorded.")
                }
            }
            .navigationTitle("Room Volume")
        }
        .background(HiddenVolumeView(view: autoVolume.systemVolume.view))
    }

    private func noiseButton(_ title: String, _ level: WritableKeyPath<VolumeSettings, Float>) -> some View {
        var changed = autoVolume.settings
        if let noise = autoVolume.noise { changed[keyPath: level] = noise }
        return Button(title) { autoVolume.settings = changed }
            .disabled(autoVolume.noise == nil || !changed.isValid)
    }
}

private struct LiveSection: View {
    let autoVolume: AutoVolume

    var body: some View {
        Section {
            Toggle("Match volume to the room", isOn: Binding(
                get: { autoVolume.isOn },
                set: { $0 ? autoVolume.turnOn() : autoVolume.turnOff() }))
            .font(.headline)

            if let noise = autoVolume.noise {
                VStack(alignment: .leading) {
                    Text("\(autoVolume.settings.loudness(of: noise).rawValue) room").font(.title2.bold())
                    Text("Volume \(autoVolume.volume.percent)").foregroundStyle(.secondary).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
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

extension Float {
    var percent: String { Double(self).formatted(.percent.precision(.fractionLength(0))) }
    var signedPercent: String {
        Double(self).formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always()))
    }
}
