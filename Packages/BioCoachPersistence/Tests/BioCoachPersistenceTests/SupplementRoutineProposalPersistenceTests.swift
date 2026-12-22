import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Supplement routine proposal persistence")
struct SupplementProposalPersistenceTests {
    @Test("AC-1: evidence proposes a change that only approval applies")
    func proactiveTimingProposalRequiresApproval() async throws {
        let repository = WellnessRoutineRepository(file: nil)
        let calendar = Self.calendar()
        let current = try Self.schedule(id: "A0000000-0000-0000-0000-000000000003")
        try await repository.saveSupplementSchedule(current)
        let logs = try Self.logs(for: current, calendar: calendar)
        for log in logs {
            try await repository.restoreSupplementLog(log)
        }
        let now = Self.date(day: 4, hour: 12, calendar: calendar)
        let firstCandidate = try SupplementRoutineProposalDetector.proposal(
            schedule: current, logs: logs, createdAt: now, calendar: calendar
        )
        let proposal = try #require(firstCandidate)
        let repeatedCandidate = try SupplementRoutineProposalDetector.proposal(
            schedule: current, logs: logs, createdAt: now, calendar: calendar
        )
        let repeated = try #require(repeatedCandidate)

        #expect(repeated == proposal)
        try await repository.propose(proposal)
        try await repository.propose(repeated)
        let pending = try await repository.snapshot()
        #expect(pending.activeSupplementSchedule == current)
        #expect(pending.supplementLogs == logs)
        #expect(pending.pendingProposal == proposal)

        try await repository.approveProposal(id: proposal.id)
        let approved = try await repository.snapshot()
        #expect(approved.activeSupplementSchedule?.scheduledMinuteOfDay == 600)
        #expect(approved.supplementLogs == logs)
        #expect(approved.pendingProposal == nil)
    }

    @Test("AC-1: rejection keeps the routine and remembers the dismissal")
    func rejectingProactiveProposalKeepsRoutine() async throws {
        let repository = WellnessRoutineRepository(file: nil)
        let calendar = Self.calendar()
        let current = try Self.schedule(id: "A0000000-0000-0000-0000-000000000004")
        try await repository.saveSupplementSchedule(current)
        let logs = try Self.logs(for: current, calendar: calendar)
        for log in logs {
            try await repository.restoreSupplementLog(log)
        }
        let candidate = try SupplementRoutineProposalDetector.proposal(
            schedule: current,
            logs: logs,
            createdAt: Self.date(day: 4, hour: 12, calendar: calendar),
            calendar: calendar
        )
        let proposal = try #require(candidate)
        try await repository.propose(proposal)
        try await repository.rejectProposal(id: proposal.id)

        let rejected = try await repository.snapshot()
        #expect(rejected.activeSupplementSchedule == current)
        #expect(rejected.supplementLogs == logs)
        #expect(rejected.pendingProposal == nil)
        #expect(rejected.dismissedSupplementProposalKeys?.contains(proposal.evidenceKey) == true)
    }

    @Test("Replacing a schedule clears the proposal made for the previous schedule")
    func replacingScheduleClearsPendingProposal() async throws {
        let repository = WellnessRoutineRepository(file: nil)
        let calendar = Self.calendar()
        let current = try Self.schedule(id: "A0000000-0000-0000-0000-000000000005")
        let replacement = try Self.schedule(id: "A0000000-0000-0000-0000-000000000006")
        let candidate = try SupplementRoutineProposalDetector.proposal(
            schedule: current,
            logs: Self.logs(for: current, calendar: calendar),
            createdAt: Self.date(day: 4, hour: 12, calendar: calendar),
            calendar: calendar
        )
        let proposal = try #require(candidate)
        try await repository.saveSupplementSchedule(current)
        try await repository.propose(proposal)
        try await repository.saveSupplementSchedule(replacement)

        let snapshot = try await repository.snapshot()
        #expect(snapshot.activeSupplementSchedule == replacement)
        #expect(snapshot.pendingProposal == nil)
    }

    private static func schedule(id: String) throws -> SupplementSchedule {
        try SupplementSchedule(
            id: UUID(uuidString: id) ?? UUID(),
            name: "Creatine",
            amount: "1",
            unit: "scoop",
            scheduledMinuteOfDay: 480
        )
    }

    private static func logs(
        for schedule: SupplementSchedule,
        calendar: Calendar
    ) throws -> [SupplementIntakeLog] {
        try (1 ... 3).map { day in
            try SupplementIntakeLog(
                scheduleID: schedule.id,
                scheduleName: schedule.name,
                amount: schedule.amount,
                unit: schedule.unit,
                loggedAt: date(day: day, hour: 10, calendar: calendar)
            )
        }
    }

    private static func calendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private static func date(day: Int, hour: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour)) ?? .distantPast
    }
}
