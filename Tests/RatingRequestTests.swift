import Foundation
import Testing
@testable import RoomVolume

struct RatingRequestTests {
    @Test func asksOnTheThirdDayOfUseAndOncePerVersion() throws {
        let defaults = try #require(UserDefaults(suiteName: "RatingRequestTests-\(UUID().uuidString)"))
        let rating = RatingRequest(defaults: defaults, version: "1.0")
        let noon = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12)))
        func day(_ number: Int) throws -> Date {
            try #require(Calendar.current.date(byAdding: .day, value: number, to: noon))
        }

        #expect(!rating.isDueAfterUse(on: noon))
        #expect(!rating.isDueAfterUse(on: noon.addingTimeInterval(60)), "The same day counts once")
        #expect(!rating.isDueAfterUse(on: noon.addingTimeInterval(120)), "The same day counts once")
        // The days do not have to follow each other.
        #expect(try !rating.isDueAfterUse(on: day(6)))
        #expect(try rating.isDueAfterUse(on: day(9)))
        #expect(try rating.isDueAfterUse(on: day(9)), "Still due if the user left before being asked")

        rating.markAsked()
        #expect(try !rating.isDueAfterUse(on: day(10)))
        #expect(try RatingRequest(defaults: defaults, version: "1.1").isDueAfterUse(on: day(11)))
    }
}
