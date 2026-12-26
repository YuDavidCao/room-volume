import MediaPlayer
import StoreKit
import SwiftUI

struct ContentView: View {
    @Bindable var autoVolume: AutoVolume
    @State private var isSettingUp = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview

    private static let helpURL = URL(string: "https://room-volume.vercel.app")!
    private static let privacyURL = URL(string: "https://room-volume.vercel.app/privacy")!

    var body: some View {
        NavigationStack {
            Form {
                LiveSection(autoVolume: autoVolume)
                Section {
                    VolumeRangeBar(settings: $autoVolume.settings, now: autoVolume.noise == nil ? nil : autoVolume.volume)
                    Button { isSettingUp = true } label: {
                        LabeledContent("What counts as quiet", value: autoVolume.settings.hasCustomNoise ? "Set by you" : "Standard")
                    }
                    .tint(.primary)
                } header: {
                    Text(autoVolume.output == .speaker ? "Range for the iPhone speaker" : "Range for headphones")
                } footer: {
                    Text(autoVolume.output == .speaker
                        ? "Headphones and Bluetooth speakers have their own range. Connect them to set it."
                        : "This also covers Bluetooth speakers. The iPhone speaker keeps its own range.")
                }
                Section {
                    Picker("Reaction speed", selection: $autoVolume.speed) {
                        ForEach(ReactionSpeed.allCases, id: \.self) { Text($0.rawValue) }
                    }
                } footer: {
                    Text(autoVolume.speed.explanation)
                }
                Section {
                    Link("Help", destination: Self.helpURL)
                    Link("Privacy policy", destination: Self.privacyURL)
                } footer: {
                    Text("Volume never goes above \(autoVolume.settings.loudVolume.percent). Keep the app open in the background: swiping it away stops it until you open it again. Sound is only measured, never recorded.")
                }
            }
            .navigationTitle("Room Volume")
        }
        .sheet(isPresented: $isSettingUp) { NoiseSetupView(autoVolume: autoVolume) }
        .background(HiddenVolumeView(view: autoVolume.systemVolume.view))
        .task(id: isWorking) { await askForRatingIfDue() }
    }

    /// On screen and doing its job.
    private var isWorking: Bool {
        scenePhase == .active && autoVolume.status == .listening && !autoVolume.isVolumeIgnored && !isSettingUp
    }

    /// iOS decides whether the request really appears, and limits it to three times a year.
    private func askForRatingIfDue() async {
        let rating = RatingRequest()
        guard isWorking, rating.isDueAfterUse() else { return }
        try? await Task.sleep(for: RatingRequest.delay)
        // Cancelled when the user left or the app stopped working.
        guard !Task.isCancelled else { return }
        rating.markAsked()
        requestReview()
    }
}

private struct LiveSection: View {
    let autoVolume: AutoVolume

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { autoVolume.isOn }, set: { _ in toggle() })) {
                Text("Match volume to the room")
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                    .onTapGesture(perform: toggle)
            }

            StatusCard(summary: autoVolume.summary, tryAgain: autoVolume.tryAgain)
            if abs(autoVolume.offset) >= 0.01 {
                HStack {
                    Text("You \(autoVolume.offset > 0 ? "added" : "took off") \(abs(autoVolume.offset).percent)")
                    Spacer()
                    // Without a style of its own, the button would take over the whole row.
                    Button("Undo", action: autoVolume.clearOffset).buttonStyle(.borderless)
                }
            }
        } footer: {
            if autoVolume.noise != nil {
                Text("Use the volume buttons any time. The app keeps your change for 30 minutes.")
            }
        }
    }

    private func toggle() { autoVolume.isOn ? autoVolume.turnOff() : autoVolume.turnOn() }
}

private struct StatusCard: View {
    let summary: StatusSummary
    let tryAgain: () -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var isTextHuge

    var body: some View {
        // Side by side, huge text would leave a column one word wide.
        let layout = isTextHuge
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            Image(systemName: summary.symbol)
                .foregroundStyle(summary.isProblem ? AnyShapeStyle(.red) : AnyShapeStyle(.tint))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.title)
                Text(summary.detail).font(.body).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .font(.title2.bold())
        .accessibilityElement(children: .combine)
        if let action = summary.action {
            Button(action.rawValue) {
                switch action {
                case .openSettings: if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                case .tryAgain, .resume: tryAgain()
                }
            }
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
}
