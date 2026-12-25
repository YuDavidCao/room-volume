import SwiftUI

/// Teaches the app what quiet and loud sound like where the user lives. The steps can be done days apart.
struct NoiseSetupView: View {
    let autoVolume: AutoVolume
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let noise = autoVolume.noise {
                        ProgressView(value: Self.fraction(noise)) { Text("What the mic hears now") }
                            .animation(.default, value: noise)
                    } else if [.starting, .listening].contains(autoVolume.status) {
                        Text("Listening…").foregroundStyle(.secondary)
                    } else {
                        Button("Start listening", action: autoVolume.tryAgain)
                    }
                } footer: {
                    Text("Do each step when you are in the right place. You can close this and come back.")
                }
                SetupStep(
                    title: "1. Somewhere quiet", hint: "For example, at home with nothing running.",
                    button: "This is quiet", autoVolume: autoVolume, level: \.quietNoise,
                    problem: "Too noisy for your quiet place. Try somewhere quieter.")
                SetupStep(
                    title: "2. Somewhere loud", hint: "For example, a busy street, a train or a café.",
                    button: "This is loud", autoVolume: autoVolume, level: \.loudNoise,
                    problem: "Too quiet for your loud place. Try somewhere noisier.")
                if autoVolume.settings.hasCustomNoise {
                    Button("Reset to the standard levels", role: .destructive) { autoVolume.settings.resetNoise() }
                }
            }
            .navigationTitle("What counts as quiet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    /// The bar's range, in dBFS: from a silent room to shouting at the phone.
    private static func fraction(_ noise: Float) -> Float { min(max((noise + 70) / 60, 0), 1) }
}

private struct SetupStep: View {
    let title: String
    let hint: String
    let button: String
    let autoVolume: AutoVolume
    let level: WritableKeyPath<VolumeSettings, Float>
    let problem: String
    @State private var justSaved = false

    var body: some View {
        Section {
            HStack {
                VStack(alignment: .leading) {
                    Text(title).font(.headline)
                    Text(hint).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if isSaved {
                    Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green)
                        .accessibilityLabel("Saved")
                }
            }
            .accessibilityElement(children: .combine)
            Button(isSaved ? "\(button) (update)" : button) {
                if let changed { autoVolume.settings = changed; justSaved.toggle() }
            }
            .disabled(changed == nil)
        } footer: {
            if autoVolume.isHolding { Text("Pause your music first, so the mic only hears the room.") }
            else if autoVolume.noise != nil, changed == nil { Text(problem) }
        }
        .sensoryFeedback(.success, trigger: justSaved)
    }

    private var isSaved: Bool { autoVolume.settings[keyPath: level] != VolumeSettings()[keyPath: level] }

    /// The settings this step would save, or nil if the room does not fit it.
    private var changed: VolumeSettings? {
        guard let noise = autoVolume.noise, !autoVolume.isHolding else { return nil }
        var settings = autoVolume.settings
        settings[keyPath: level] = noise
        return settings.isValid ? settings : nil
    }
}
