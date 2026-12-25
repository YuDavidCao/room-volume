import SwiftUI

@main
struct RoomVolumeApp: App {
    @State private var autoVolume = AutoVolume()

    var body: some Scene {
        WindowGroup { ContentView(autoVolume: autoVolume) }
    }
}
