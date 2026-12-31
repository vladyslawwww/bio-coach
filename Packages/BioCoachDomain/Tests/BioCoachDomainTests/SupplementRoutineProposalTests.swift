import BioCoachDomain
import Foundation
import Testing

@Suite("Supplement routine proposals")
struct SupplementRoutineProposalTests {
    @Test("AC-1: repeated logs at another time surface an auditable routine proposal")
    func repeatedTimingPatternCreatesProposal() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let schedule = try SupplementSchedule(
            id: UUID(uuidString: "A0000000-0000-0000-0000-000000000001") ?? UUID(),
            name: "Creatine",
            amount: "1",
            unit: "scoop",
            scheduledMinuteOfDay: 8 * 60
        )
        let logs = try (1 ... 3).map { day in
            try SupplementIntakeLog(
                id: UUID(uuidString: "B0000000-0000-0000-0000-00000000000\(day)") ?? UUID(),
                scheduleID: schedule.id,
                scheduleName: schedule.name,
                amount: schedule.amount,
                unit: schedule.unit,
                loggedAt: date(day: day, hour: 10, minute: 30, calendar: calendar)
            )
        }

        let proposal = try SupplementRoutineProposalDetector.proposal(
            schedule: schedule,
            logs: logs,
            createdAt: date(day: 4, hour: 12, calendar: calendar),
            calendar: calendar
        )

        #expect(proposal?.proposedSchedule.scheduledMinuteOfDay == 10 * 60 + 30)
        #expect(proposal?.currentScheduleID == schedule.id)
        #expect(proposal?.evidenceLogIDs == logs.map(\.id))
        #expect(proposal?.reason.contains("logs") == true)
        #expect(proposal?.evidence.contains("3") == true)
        #expect(proposal?.uncertainty.isEmpty == false)
    }

    @Test("Only the last log of each day decides the suggested time, whatever order logs arrive in")
    func lastLogOfDayCounts() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let schedule = try SupplementSchedule(
            name: "Creatine", amount: "1", unit: "scoop", scheduledMinuteOfDay: 8 * 60
        )
        let logs = try (1 ... 3).flatMap { day in
            try [18, 9].map { hour in
                try SupplementIntakeLog(
                    scheduleID: schedule.id,
                    scheduleName: schedule.name,
                    amount: schedule.amount,
                    unit: schedule.unit,
                    loggedAt: date(day: day, hour: hour, calendar: calendar)
                )
            }
        }
        for ordered in [logs, logs.reversed()] {
            let proposal = try SupplementRoutineProposalDetector.proposal(
                schedule: schedule,
                logs: ordered,
                createdAt: date(day: 4, hour: 12, calendar: calendar),
                calendar: calendar
            )
            #expect(proposal?.proposedSchedule.scheduledMinuteOfDay == 18 * 60)
        }
    }

    @Test("AC-1: repeated evaluation of unchanged evidence returns the same proposal")
    func repeatedEvaluationIsStable() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let schedule = try SupplementSchedule(
            id: UUID(uuidString: "A0000000-0000-0000-0000-000000000002") ?? UUID(),
            name: "Creatine",
            amount: "1",
            unit: "scoop",
            scheduledMinuteOfDay: 8 * 60
        )
        let logs = try (1 ... 3).map { day in
            try SupplementIntakeLog(
                id: UUID(uuidString: "C0000000-0000-0000-0000-00000000000\(day)") ?? UUID(),
                scheduleID: schedule.id,
                scheduleName: schedule.name,
                amount: schedule.amount,
                unit: schedule.unit,
                loggedAt: date(day: day, hour: 10, calendar: calendar)
            )
        }
        let now = date(day: 4, hour: 12, calendar: calendar)

        let first = try SupplementRoutineProposalDetector.proposal(
            schedule: schedule, logs: logs, createdAt: now, calendar: calendar
        )
        let repeated = try SupplementRoutineProposalDetector.proposal(
            schedule: schedule, logs: logs, createdAt: now, calendar: calendar
        )

        #expect(repeated == first)
    }

    @Test("AC-1: insufficient or inconsistent logs do not suggest a change")
    func weakTimingEvidenceDoesNotCreateProposal() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let schedule = try SupplementSchedule(
            name: "Creatine", amount: "1", unit: "scoop", scheduledMinuteOfDay: 8 * 60
        )
        let logs = try [9, 12].enumerated().map { index, hour in
            try SupplementIntakeLog(
                scheduleID: schedule.id,
                scheduleName: schedule.name,
                amount: schedule.amount,
                unit: schedule.unit,
                loggedAt: date(day: index + 1, hour: hour, calendar: calendar)
            )
        }

        #expect(try SupplementRoutineProposalDetector.proposal(
            schedule: schedule,
            logs: logs,
            createdAt: date(day: 4, hour: 12, calendar: calendar),
            calendar: calendar
        ) == nil)
    }

    private func date(day: Int, hour: Int, minute: Int = 0, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(
            year: 2026,
            month: 3,
            day: day,
            hour: hour,
            minute: minute
        )) ?? .distantPast
    }
}
