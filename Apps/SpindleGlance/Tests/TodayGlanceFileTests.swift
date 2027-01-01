import Foundation
import SpindleDomain
import Testing

// WHITEBOX: The app, widgets and Watch compile these sources directly, with no public library API.
@testable import SpindleGlance

@Suite("The file widgets and watch faces read")
struct TodayGlanceFileTests {
    private func glance(_ dayID: String) -> TodayGlance {
        TodayGlance(
            dayID: dayID,
            isPaused: false,
            steps: [],
            goals: [],
            water: .init(loggedMillilitres: 750, routine: .standard),
            slotStarts: []
        )
    }

    @Test("Days survive saving, and saving the same days again changes nothing")
    func roundTrip() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let file = TodayGlanceFile(url: folder.appending(path: "glance.plist"))
        #expect(file.load().isEmpty)

        let days = [glance("1970-01-02"), glance("1970-01-03")]
        #expect(try file.save(days))
        #expect(try !file.save(days))
        #expect(file.load() == days)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        #expect(file.day(Date(timeIntervalSince1970: 86400), calendar: calendar) == days[0])
        #expect(file.day(Date(timeIntervalSince1970: 86399), calendar: calendar) == nil)
        #expect(file.day(Date(timeIntervalSince1970: 3 * 86400), calendar: calendar) == nil)
        try FileManager.default.removeItem(at: folder)
    }

    @Test("A damaged file reads as empty and can be replaced")
    func damaged() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try Data("broken".utf8).write(to: url)
        let file = TodayGlanceFile(url: url)
        #expect(file.load().isEmpty)
        #expect(try file.save([glance("1970-01-01")]))
        #expect(file.load().count == 1)
        try FileManager.default.removeItem(at: url)
    }

    @Test("Without a shared folder nothing is written")
    func noFolder() throws {
        #expect(try !TodayGlanceFile(url: nil).save([glance("1970-01-01")]))
    }
}
