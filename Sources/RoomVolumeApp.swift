import SwiftUI

@main
struct RoomVolumeApp: App {
    /// The tests run inside the app. If it started listening on its own there, it would get in their way.
    private static let isTesting = ProcessInfo.processInfo.environment["IS_TESTING"] != nil
    @State private var autoVolume = AutoVolume()

    var body: some Scene {
        WindowGroup {
            ContentView(autoVolume: autoVolume)
                .task { if !Self.isTesting { autoVolume.turnOnIfLeftOn() } }
                .onOpenURL { if $0 == RoomVolumeAttributes.resumeURL { autoVolume.resumeIfPaused() } }
        }
    }
}
