import BioCoachDomain
import Foundation
import Testing

@Suite("Calendar routine pause proposals")
struct RoutinePauseTests {
    @Test("A zero-duration pause cannot be proposed")
    func rejectsEmptyPause() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(throws: DomainValidationError.invalidRoutinePauseRange) {
            try RoutinePauseProposal(
                startDate: start,
                endDate: start,
                reason: "Holiday",
                calendarEventIDs: []
            )
        }
    }

    @Test("AC-1: A holiday event creates an unconfirmed range suggestion")
    func holidayEventSuggestsButDoesNotApplyPause() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let window = CalendarBusyWindow(
            id: "holiday-fixture",
            calendarId: "synthetic-calendar",
            title: "Family holiday",
            startDate: start,
            endDate: start + 4 * 86400,
            isAllDay: true
        )

        let finished = CalendarBusyWindow(
            id: "previous-trip",
            calendarId: "synthetic-calendar",
            title: "Travel",
            startDate: start - 86400,
            endDate: start - 60,
            isAllDay: true
        )
        let proposal = try RoutinePauseProposalDetector.proposal(
            from: [finished, window],
            createdAt: start - 60
        )

        #expect(proposal?.startDate == start)
        #expect(proposal?.endDate == start + 4 * 86400)
        #expect(proposal?.calendarEventIDs == ["holiday-fixture"])
        #expect(proposal?.confirming().isActive(at: start + 86400) == true)
    }

    @Test("AC-1: Ordinary calendar events do not suggest a routine pause")
    func ordinaryEventDoesNotSuggestPause() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let window = CalendarBusyWindow(
            id: "meeting-fixture",
            calendarId: "synthetic-calendar",
            title: "Project review",
            startDate: start,
            endDate: start + 86400
        )

        #expect(try RoutinePauseProposalDetector.proposal(from: [window], createdAt: start) == nil)
    }

    @Test("AC-1: An ended holiday event does not create a stale pause proposal")
    func endedHolidayDoesNotSuggestPause() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let window = CalendarBusyWindow(
            id: "past-holiday-fixture",
            calendarId: "synthetic-calendar",
            title: "Past vacation",
            startDate: start,
            endDate: start + 4 * 86400,
            isAllDay: true
        )

        #expect(try RoutinePauseProposalDetector.proposal(
            from: [window],
            createdAt: start + 5 * 86400
        ) == nil)
    }

    @Test("AC-1: a routine pause is active at its inclusive start")
    func pauseIncludesItsStartInstant() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let pause = try RoutinePauseProposal(
            startDate: start,
            endDate: start + 3 * 86400,
            reason: "Holiday",
            calendarEventIDs: [],
            createdAt: start - 60
        ).confirming()

        #expect(pause.isActive(at: start))
    }
}
