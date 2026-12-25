/// What the app is doing, in plain words, and what the user can do about it.
struct StatusSummary: Equatable {
    enum Action: String {
        case openSettings = "Open Settings"
        case tryAgain = "Try again"
        case resume = "Resume"
    }

    let symbol: String
    let title: String
    let detail: String
    var action: Action?
    var isProblem = false
}

extension AutoVolume {
    var summary: StatusSummary {
        switch status {
        case .off:
            StatusSummary(symbol: "speaker.slash", title: "Off", detail: "Turn this on, then play something in any app.")
        case .starting:
            StatusSummary(symbol: "ear", title: "Starting…", detail: "Turning on the microphone.")
        case .paused:
            StatusSummary(
                symbol: "pause.circle", title: "Paused", detail: "The microphone is off.", action: .resume)
        case .interrupted:
            StatusSummary(
                symbol: "pause.circle", title: "Paused",
                detail: "A call or another app took the microphone.", action: .resume)
        case .failed(.microphoneDenied):
            StatusSummary(
                symbol: "mic.slash", title: "Microphone is off",
                detail: "Allow the microphone so the app can hear how noisy the room is.",
                action: .openSettings, isProblem: true)
        case .failed(.noMicrophone):
            StatusSummary(
                symbol: "mic.slash", title: "Can't use the microphone",
                detail: "Another app may be using it. Close that app, then try again.",
                action: .tryAgain, isProblem: true)
        case .listening where !systemVolume.isControllable:
            StatusSummary(
                symbol: "exclamationmark.triangle", title: "Can't change the volume",
                detail: "This device doesn't let apps move its volume.", isProblem: true)
        case .listening where isVolumeIgnored:
            StatusSummary(
                symbol: "exclamationmark.triangle", title: "Volume isn't responding",
                detail: "iOS is ignoring volume changes right now.", action: .tryAgain, isProblem: true)
        case .listening where isHolding:
            StatusSummary(
                symbol: "speaker.wave.2", title: "Holding at \(systemVolume.current.percent)",
                detail: "This iPhone can't tell its own sound from the room, so the volume only adjusts while nothing is playing.")
        case .listening:
            if let noise {
                StatusSummary(
                    symbol: "ear", title: "\(settings.loudness(of: noise).rawValue) room", detail: "Volume \(volume.percent)")
            } else {
                StatusSummary(symbol: "ear", title: "Listening…", detail: "Measuring the room.")
            }
        }
    }
}
