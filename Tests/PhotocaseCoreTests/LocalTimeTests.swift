import Foundation
import Testing

@testable import PhotocaseCore

@Suite struct LocalTimeTests {
    @Test(arguments: [
        "2026:08:14 23:30:05", "2026-08-14T23:30:05", "2026-08-14T23:30:05+0900", "2026:08:14 23:30:05\0",
    ])
    func readsTheFormsThatPhotosAndVideosUse(text: String) {
        #expect(
            LocalTime(text: text) == LocalTime(year: 2026, month: 8, day: 14, hour: 23, minute: 30, second: 5))
    }

    @Test(arguments: [
        "", "2026", "0000:00:00 00:00:00", "    :  :     :  :  ", "2026:13:01 00:00:00", "2026:02:29 00:00:00",
        "2026:08:14 24:00:00", "2026:08:14 23:60:00", "2026:08-14 23:30:05", "2026:08:1４ 23:30:05",
    ])
    func refusesWhatNoClockShows(text: String) {
        #expect(LocalTime(text: text) == nil)
    }

    @Test func knowsLeapYears() {
        #expect(LocalTime(text: "2028:02:29 00:00:00") != nil)
        #expect(LocalTime(text: "2000:02:29 00:00:00") != nil)
        #expect(LocalTime(text: "2100:02:29 00:00:00") == nil)
    }

    @Test func writesWhatItReads() {
        let time = LocalTime(year: 987, month: 1, day: 2, hour: 3, minute: 4, second: 5)
        #expect(time.text == "0987-01-02T03:04:05")
        #expect(LocalTime(text: time.text) == time)
    }

    @Test func showsAMomentInATimeZone() throws {
        let moment = Date(timeIntervalSince1970: 0)
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
        #expect(LocalTime(moment, in: tokyo)?.text == "1970-01-01T09:00:00")
    }

    /// Written, such a time could not be read again, and with it the whole photo list. The second one is 29 February
    /// 1500, which the system's calendar has: before 1582 it is the Julian one.
    @Test(arguments: [-62_135_769_601, -14_825_894_400, 253_402_300_800, 0x1p62])
    func isNilWhereItsTextCouldNotBeRead(seconds: Double) {
        #expect(LocalTime(Date(timeIntervalSince1970: seconds), in: .gmt) == nil)
    }

    @Test(arguments: [(-62_135_769_600, "0001-01-01T00:00:00"), (253_402_300_799, "9999-12-31T23:59:59")])
    func readsWhatItWritesOfTheFirstAndTheLastYear(seconds: Double, text: String) throws {
        let time = try #require(LocalTime(Date(timeIntervalSince1970: seconds), in: .gmt))
        #expect(time.text == text)
        #expect(LocalTime(text: text) == time)
    }
}
