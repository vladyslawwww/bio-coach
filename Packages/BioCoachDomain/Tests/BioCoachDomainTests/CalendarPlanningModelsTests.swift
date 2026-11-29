import BioCoachDomain
import Foundation
import Testing

@Suite("BioCoachDomain Calendar Planning Validation")
struct CalendarPlanningModelsTests {
    private let day = Date(timeIntervalSince1970: 1_760_000_000)

    @Test("AC-1: CalendarPlanRequest rejects unbounded bufferMinutes on init and JSON decode")
    func rejectsInvalidBufferMinutes() throws {
        #expect(
            throws: CalendarValidationError.outOfBoundsDuration(
                field: "bufferMinutes",
                value: Int.max,
                min: 0,
                max: 180
            )
        ) {
            _ = try CalendarPlanRequest(targetDate: day, bufferMinutes: Int.max)
        }

        #expect(
            throws: CalendarValidationError.outOfBoundsDuration(
                field: "bufferMinutes",
                value: -1,
                min: 0,
                max: 180
            )
        ) {
            _ = try CalendarPlanRequest(targetDate: day, bufferMinutes: -1)
        }

        let malformedJSON = Data(
            """
            {
              "targetDate": 1760000000,
              "timeZoneIdentifier": "UTC",
              "dayStartHour24": 7.0,
              "dayEndHour24": 21.0,
              "sleepWindDownHour24": 22.0,
              "preferredGymDurationMinutes": 60,
              "preferredWalkDurationMinutes": 30,
              "bufferMinutes": 9999,
              "allowMVSFallback": true
            }
            """.utf8
        )
        #expect(
            throws: CalendarValidationError.outOfBoundsDuration(
                field: "bufferMinutes",
                value: 9999,
                min: 0,
                max: 180
            )
        ) {
            _ = try JSONDecoder().decode(CalendarPlanRequest.self, from: malformedJSON)
        }
    }

    @Test("AC-1: CalendarPlanRequest rejects invalid hours, wind-down, durations, and time zones")
    func rejectsInvalidPlanningBounds() {
        #expect(throws: CalendarValidationError.invalidPlanningHours(
            dayStartHour24: 20.0,
            dayEndHour24: 8.0
        )) {
            _ = try CalendarPlanRequest(targetDate: day, dayStartHour24: 20.0, dayEndHour24: 8.0)
        }
        #expect(throws: CalendarValidationError.invalidPlanningHours(
            dayStartHour24: 10.0,
            dayEndHour24: 10.0
        )) {
            _ = try CalendarPlanRequest(targetDate: day, dayStartHour24: 10.0, dayEndHour24: 10.0)
        }
        #expect(throws: CalendarValidationError.invalidPlanningHours(
            dayStartHour24: -1.0,
            dayEndHour24: 21.0
        )) {
            _ = try CalendarPlanRequest(targetDate: day, dayStartHour24: -1.0, dayEndHour24: 21.0)
        }
        #expect(throws: CalendarValidationError.invalidWindDownHour(25.0)) {
            _ = try CalendarPlanRequest(targetDate: day, sleepWindDownHour24: 25.0)
        }
        #expect(throws: CalendarValidationError.invalidTimeZone("Mars/Olympus")) {
            _ = try CalendarPlanRequest(targetDate: day, timeZoneIdentifier: "Mars/Olympus")
        }
        #expect(
            throws: CalendarValidationError.outOfBoundsDuration(
                field: "preferredGymDurationMinutes",
                value: 14,
                min: 15,
                max: 240
            )
        ) {
            _ = try CalendarPlanRequest(targetDate: day, preferredGymDurationMinutes: 14)
        }
        #expect(
            throws: CalendarValidationError.outOfBoundsDuration(
                field: "preferredWalkDurationMinutes",
                value: 9,
                min: 10,
                max: 240
            )
        ) {
            _ = try CalendarPlanRequest(targetDate: day, preferredWalkDurationMinutes: 9)
        }
    }

    @Test(
        "AC-1: BusyWindow, TimeInterval, and PlannedActivityBlock reject reversed ranges on init and decode"
    )
    func rejectsReversedTimeRanges() throws {
        let later = day.addingTimeInterval(3600)

        #expect(throws: CalendarValidationError.invalidTimeRange(field: "busyWindow")) {
            _ = try CalendarBusyWindow(id: "b1", calendarId: "work", startDate: later, endDate: day)
        }
        #expect(throws: CalendarValidationError.invalidTimeRange(field: "timeInterval")) {
            _ = try CalendarTimeInterval(startDate: later, endDate: day)
        }
        #expect(throws: CalendarValidationError.invalidTimeRange(field: "plannedBlock")) {
            _ = try PlannedActivityBlock(activityKind: .gym, startDate: day, endDate: day)
        }

        // Zero-duration busy windows and time intervals are valid boundary values (duration 0).
        let pointBusy = try CalendarBusyWindow(id: "pt", calendarId: "work", startDate: day, endDate: day)
        #expect(pointBusy.durationMinutes == 0)
        let emptyInterval = try CalendarTimeInterval(startDate: day, endDate: day)
        #expect(emptyInterval.durationMinutes == 0)

        let reversedBlockJSON = Data(
            """
            {
              "id": "00000000-0000-0000-0001-000000000001",
              "activityKind": "gym",
              "startDate": 1760003600,
              "endDate": 1760000000,
              "createdAt": 1760000000
            }
            """.utf8
        )
        #expect(throws: CalendarValidationError.invalidTimeRange(field: "plannedBlock")) {
            _ = try JSONDecoder().decode(PlannedActivityBlock.self, from: reversedBlockJSON)
        }
    }

    @Test("AC-2: PlannedActivityBlock overlap uses half-open semantics")
    func plannedBlockOverlapSemantics() throws {
        let first = try PlannedActivityBlock(
            activityKind: .gym,
            startDate: day,
            endDate: day.addingTimeInterval(3600)
        )
        let touching = try PlannedActivityBlock(
            activityKind: .walk,
            startDate: day.addingTimeInterval(3600),
            endDate: day.addingTimeInterval(5400)
        )
        let overlapping = try PlannedActivityBlock(
            activityKind: .walk,
            startDate: day.addingTimeInterval(1800),
            endDate: day.addingTimeInterval(3600)
        )

        #expect(!first.overlaps(touching))
        #expect(!touching.overlaps(first))
        #expect(first.overlaps(overlapping))
        #expect(overlapping.overlaps(first))
        #expect(first.durationMinutes == 60)
    }

    @Test("AC-2: Minimum Viable Session blocks enforce fixed 15-minute duration on init and decode")
    func minimumViableSessionEnforcesFixedDuration() throws {
        let validMVS = try PlannedActivityBlock(
            activityKind: .minimumViableSession,
            startDate: day,
            endDate: day.addingTimeInterval(15 * 60)
        )
        #expect(validMVS.durationMinutes == CalendarPlanRequest.minimumViableSessionMinutes)

        #expect(
            throws: CalendarValidationError.outOfBoundsDuration(
                field: "minimumViableSession",
                value: 30,
                min: 15,
                max: 15
            )
        ) {
            _ = try PlannedActivityBlock(
                activityKind: .minimumViableSession,
                startDate: day,
                endDate: day.addingTimeInterval(30 * 60)
            )
        }

        let invalidMVSJSON = Data(
            """
            {
              "id": "00000000-0000-0000-0003-000000000001",
              "activityKind": "minimumViableSession",
              "startDate": 1760000000,
              "endDate": 1760001800,
              "createdAt": 1760000000
            }
            """.utf8
        )
        #expect(
            throws: CalendarValidationError.outOfBoundsDuration(
                field: "minimumViableSession",
                value: 30,
                min: 15,
                max: 15
            )
        ) {
            _ = try JSONDecoder().decode(PlannedActivityBlock.self, from: invalidMVSJSON)
        }
    }
}
