import ActivityKit
import SwiftUI
import WidgetKit

@main
struct RoomVolumeWidgets: WidgetBundle {
    var body: some Widget { RoomVolumeLiveActivity() }
}

struct RoomVolumeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RoomVolumeAttributes.self) { context in
            let shown = Shown(context)
            HStack(spacing: 14) {
                Image(systemName: shown.symbol).font(.title2).foregroundStyle(.tint).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(shown.title).font(.headline)
                    Text(shown.detail).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
                if shown.isRunning { PauseButton() }
            }
            .padding()
            .widgetURL(shown.url)
        } dynamicIsland: { context in
            let shown = Shown(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: shown.symbol).font(.title2).foregroundStyle(.tint).padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack {
                        Text(shown.title).font(.headline)
                        Text(shown.detail).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if shown.isRunning { PauseButton() }
                }
            } compactLeading: {
                Image(systemName: shown.symbol).foregroundStyle(.tint)
            } compactTrailing: {
                Text(shown.short).monospacedDigit()
            } minimal: {
                Image(systemName: shown.symbol).foregroundStyle(.tint)
            }
            .widgetURL(shown.url)
        }
    }
}

private struct PauseButton: View {
    var body: some View {
        Button(intent: PauseIntent()) { Image(systemName: "pause.fill") }
            .buttonBorderShape(.circle)
            .accessibilityLabel("Pause")
    }
}

/// The app refreshes the activity while it runs, so an old one means the app was closed.
private struct Shown {
    let symbol, title, detail, short: String
    let isRunning: Bool
    let url: URL?

    init(_ context: ActivityViewContext<RoomVolumeAttributes>) {
        let state = context.state
        isRunning = !context.isStale && !state.isPaused
        let volume = Double(state.volume).formatted(.percent.precision(.fractionLength(0)))
        symbol = isRunning ? "ear" : "pause.circle"
        title = context.isStale && !state.isPaused ? "Stopped" : state.title
        detail = isRunning ? "Volume \(volume)" : "Tap to resume"
        short = isRunning ? volume : "Off"
        url = isRunning ? nil : RoomVolumeAttributes.resumeURL
    }
}
