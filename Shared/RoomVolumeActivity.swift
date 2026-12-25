import ActivityKit
import AppIntents
import Foundation

/// What the Lock Screen and Dynamic Island show. Used by the app and by the widget.
struct RoomVolumeAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var volume: Float
        var isPaused: Bool
    }

    /// Opening the app with this link resumes. iOS does not let a button start the mic from outside the app.
    static let resumeURL = URL(string: "roomvolume://resume")!
}

struct PauseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause Room Volume"
    static let isDiscoverable = false
    static let requested = Notification.Name("PauseIntent.requested")

    /// iOS runs this inside the app, not the widget.
    @MainActor func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: Self.requested, object: nil)
        return .result()
    }
}
