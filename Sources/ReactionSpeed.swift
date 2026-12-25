/// How quickly the volume follows the room.
enum ReactionSpeed: String, CaseIterable {
    case relaxed = "Relaxed"
    case normal = "Normal"
    case fast = "Fast"

    /// How many levels the app looks back on, at ten a second. Noise must fill most of them before the volume rises.
    var windowSize: Int {
        switch self {
        case .relaxed: 80
        case .normal: 30
        case .fast: 15
        }
    }

    /// The most the volume moves per decision, at ten a second.
    var step: Float {
        switch self {
        case .relaxed: 0.005
        case .normal: 0.01
        case .fast: 0.02
        }
    }

    var explanation: String {
        switch self {
        case .relaxed: "Waits until noise has lasted about 6 seconds, then changes the volume slowly."
        case .normal: "Starts changing the volume after 2 to 3 seconds of noise."
        case .fast: "Starts changing the volume after about a second. Short noises can move it too."
        }
    }
}
