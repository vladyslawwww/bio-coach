import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: CalendarPlanner is app-internal; this test injects synthetic persisted choices.
@testable import BioCoachCalendarPlanning

@MainActor
@Test("Persisted repeated choices rank the suggestion inside explicit availability")
func persistedCoachPreferenceRanksOnlyAvailableSlots() async throws {
    let preferences = CoachPreferenceRepository(file: nil)
    for _ in 0 ..< 3 {
        _ = try await preferences.recordChoice(minuteOfDay: 600)
    }
    let source = InMemoryCalendarDataSource(
        status: .denied,
        calendars: []
    )
    let planner = CalendarPlanner(
        repository: ActivityPlanRepository(file: nil),
        source: source,
        preferenceRepository: preferences
    )
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 30)))
    let eight = day.addingTimeInterval(8 * 3600)
    let noon = day.addingTimeInterval(12 * 3600)

    await planner.find(start: eight, end: noon, duration: 1800)
    #expect(planner.suggestion?.start == day.addingTimeInterval(10 * 3600))

    let narrowStart = day.addingTimeInterval(8 * 3600)
    let narrowEnd = day.addingTimeInterval(9 * 3600)
    await planner.find(start: narrowStart, end: narrowEnd, duration: 1800)
    #expect(planner.suggestion?.start == narrowStart)
}
