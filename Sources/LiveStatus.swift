import ActivityKit
import Foundation

/// Keeps the Lock Screen and Dynamic Island up to date. The app works the same if the user has turned these off.
@MainActor
final class LiveStatus {
    private static let minimumInterval: TimeInterval = 1
    private static let refreshInterval: TimeInterval = 5 * 60
    private static let staleAfter: TimeInterval = 10 * 60

    private var activityID: String?
    private var shown: RoomVolumeAttributes.ContentState?
    private var shownAt = Date.distantPast

    init() {
        // Left behind when the app was closed while running.
        for old in Activity<RoomVolumeAttributes>.activities.map(\.id) { Task { await Self.end(old) } }
    }

    /// Cheap to call often: it only updates when something changed, at most once a second.
    /// `now` always updates, for changes that will not be followed by another call.
    func show(_ state: RoomVolumeAttributes.ContentState, now: Bool = false) {
        let age = Date.now.timeIntervalSince(shownAt)
        let isDue = age >= Self.minimumInterval && (state != shown || age >= Self.refreshInterval)
        guard now || isDue else { return }
        shown = state
        shownAt = .now
        let content = ActivityContent(state: state, staleDate: .now + Self.staleAfter)
        if let activityID, Self.isShowing(activityID) {
            Task { await Self.update(activityID, content) }
        } else if let new = try? Activity.request(attributes: RoomVolumeAttributes(), content: content).id {
            // Fails when the user has turned Live Activities off, which is their choice, and in the background.
            if let activityID { Task { await Self.end(activityID) } }
            activityID = new
        }
    }

    func end() {
        guard let activityID else { return }
        self.activityID = nil
        shown = nil
        shownAt = .distantPast
        Task { await Self.end(activityID) }
    }

    /// False once the user swiped it away, or iOS ended it, which happens after eight hours.
    private static func isShowing(_ id: String) -> Bool {
        let state = Activity<RoomVolumeAttributes>.activities.first { $0.id == id }?.activityState
        return state == .active || state == .stale
    }

    // By id, because an `Activity` may not cross from the main actor to where these run.

    private nonisolated static func update(
        _ id: String, _ content: ActivityContent<RoomVolumeAttributes.ContentState>
    ) async {
        for activity in Activity<RoomVolumeAttributes>.activities where activity.id == id {
            await activity.update(content)
        }
    }

    private nonisolated static func end(_ id: String) async {
        for activity in Activity<RoomVolumeAttributes>.activities where activity.id == id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
