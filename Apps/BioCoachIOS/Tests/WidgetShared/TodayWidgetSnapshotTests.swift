import Foundation
import Testing

// WHITEBOX: The app and widget compile these shared sources directly, with no public library API.
@testable import BioCoachWidgetShared

struct TodayWidgetSnapshotTests {
    private let now = Date(timeIntervalSince1970: 1_772_971_200)

    @Test(arguments: [
        (false, false, TodayWidgetLink.checkIn),
        (false, true, TodayWidgetLink.checkIn),
        (true, false, TodayWidgetLink.training),
        (true, true, TodayWidgetLink.today),
    ])
    func ac1SelectsNextAction(hasCheckIn: Bool, hasWorkout: Bool, expected: TodayWidgetLink) {
        let calendar = utcCalendar()
        let snapshot = TodayWidgetSnapshot(
            date: now,
            calendar: calendar,
            hasCheckIn: hasCheckIn,
            hasWorkout: hasWorkout
        )

        #expect(TodayWidgetSnapshot.action(for: now, calendar: calendar, snapshot: snapshot) == expected)
    }

    @Test func ac2MissingSnapshotOpensCheckIn() {
        #expect(TodayWidgetSnapshot.action(for: now, calendar: utcCalendar(), snapshot: nil) == .checkIn)
    }

    @Test func ac2MidnightAndClockChangesInvalidateSnapshot() throws {
        let calendar = utcCalendar()
        let beforeMidnight = Date(timeIntervalSince1970: 1_772_927_999)
        let midnight = Date(timeIntervalSince1970: 1_772_928_000)
        let snapshot = TodayWidgetSnapshot(
            date: beforeMidnight,
            calendar: calendar,
            hasCheckIn: true,
            hasWorkout: true
        )
        var newTimeZone = calendar
        newTimeZone.timeZone = try #require(TimeZone(secondsFromGMT: 3600))
        let previousDay = Date(timeIntervalSince1970: 1_772_841_599)

        #expect(TodayWidgetSnapshot
            .action(for: beforeMidnight, calendar: calendar, snapshot: snapshot) == .today)
        #expect(TodayWidgetSnapshot.action(for: midnight, calendar: calendar, snapshot: snapshot) == .checkIn)
        #expect(TodayWidgetSnapshot
            .action(for: previousDay, calendar: calendar, snapshot: snapshot) == .checkIn)
        #expect(TodayWidgetSnapshot
            .action(for: beforeMidnight, calendar: newTimeZone, snapshot: snapshot) == .checkIn)
    }

    @Test func ac2ReplacesUnreadableSharedSnapshot() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let file = directory.appending(path: "today-widget.plist")
        let calendar = utcCalendar()
        let snapshot = TodayWidgetSnapshot(date: now, calendar: calendar, hasCheckIn: true, hasWorkout: false)

        #expect(TodayWidgetSnapshot.load(from: file) == nil)
        try Data("invalid".utf8).write(to: file)
        #expect(TodayWidgetSnapshot.load(from: file) == nil)
        #expect(try snapshot.writeIfChanged(to: file))
        let rewroteSnapshot = try snapshot.writeIfChanged(to: file)
        #expect(!rewroteSnapshot)
        #expect(TodayWidgetSnapshot
            .action(for: now, calendar: calendar, snapshot: .load(from: file)) == .training)

        try FileManager.default.removeItem(at: directory)
    }

    @Test func removingStepsReportsWhenTodaysListIsFinished() {
        let calendar = utcCalendar()
        var snapshot = TodayWidgetSnapshot(date: now, calendar: calendar, hasCheckIn: true, hasWorkout: true)
        snapshot.summary = .init(
            steps: ["weigh", "stack", "mood"].map { .init(id: $0, title: $0) },
            pillarStatuses: [true],
            streakWeeks: 2
        )
        let tomorrow = now.addingTimeInterval(86400)
        let removedStale = snapshot.removeSteps(["weigh", "stack", "mood"], on: tomorrow, calendar: calendar)
        #expect(!removedStale)
        let removedSome = snapshot.removeSteps(["weigh", "stack"], on: now, calendar: calendar)
        #expect(!removedSome)
        #expect(snapshot.summary?.steps.map(\.id) == ["mood"])
        let removedLast = snapshot.removeSteps(["mood"], on: now, calendar: calendar)
        #expect(removedLast)
        #expect(snapshot.summary?.streakWeeks == 2)
        let removedAgain = snapshot.removeSteps(["mood"], on: now, calendar: calendar)
        #expect(!removedAgain)
    }

    private func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }
}
