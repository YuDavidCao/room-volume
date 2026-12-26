import Foundation

/// Decides when to ask for an App Store rating: after the app has worked on a few different days, once per version.
struct RatingRequest {
    static let daysNeeded = 3
    /// Longer than the app needs to notice that iOS ignores its volume changes, so it never asks while it fails.
    static let delay = Duration.seconds(5)
    private static let daysUsedKey = "rating.daysUsed"
    private static let lastDayKey = "rating.lastDay"
    private static let askedVersionKey = "rating.askedVersion"

    var defaults = UserDefaults.standard
    var version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    /// Counts the day as a day of use, then says whether it is time to ask.
    func isDueAfterUse(on day: Date = .now) -> Bool {
        let lastDay = defaults.object(forKey: Self.lastDayKey) as? Date
        if !(lastDay.map { Calendar.current.isDate($0, inSameDayAs: day) } ?? false) {
            defaults.set(defaults.integer(forKey: Self.daysUsedKey) + 1, forKey: Self.daysUsedKey)
            defaults.set(day, forKey: Self.lastDayKey)
        }
        return defaults.integer(forKey: Self.daysUsedKey) >= Self.daysNeeded
            && defaults.string(forKey: Self.askedVersionKey) != version
    }

    func markAsked() { defaults.set(version, forKey: Self.askedVersionKey) }
}
