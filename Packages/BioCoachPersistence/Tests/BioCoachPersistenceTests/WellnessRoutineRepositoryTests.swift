import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Local wellness routines")
struct WellnessRoutineRepositoryTests {
    @Test("AC-1: A confirmed date range pauses prompts and can end early without losing logs")
    func confirmedRoutinePausePreservesHistoryAndEndsEarly() async throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "routine-pause-\(UUID().uuidString).json")
        let repository = WellnessRoutineRepository(file: file)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let end = start.addingTimeInterval(7 * 86400)
        let water = try WaterRoutine(bottleAmountMillilitres: 500)
        try await repository.saveWaterRoutine(water)
        let log = try await repository.logConfiguredWater(at: start)
        let proposal = try RoutinePauseProposal(
            startDate: start,
            endDate: end,
            reason: "A synthetic all-day travel event",
            calendarEventIDs: ["fixture-trip"]
        )

        try await repository.proposePause(proposal)
        #expect(try await repository.snapshot().routinePause == nil)
        #expect(try await repository.snapshot().pendingPauseProposal == proposal)

        try await repository.confirmPauseProposal(id: proposal.id)
        let confirmed = try await WellnessRoutineRepository(file: file).snapshot()
        #expect(confirmed.routinePause?.isActive(at: start + 86400) == true)
        #expect(confirmed.waterRoutine == water)
        #expect(confirmed.waterLogs == [log])

        try await WellnessRoutineRepository(file: file).endPause(at: start + 2 * 86400)
        let resumed = try await WellnessRoutineRepository(file: file).snapshot()
        #expect(resumed.routinePause?.isActive(at: start + 2 * 86400) == false)
        #expect(resumed.waterLogs == [log])
        try FileManager.default.removeItem(at: file)
    }

    @Test("AC-1: configured and custom water plus scheduled supplements persist with provenance")
    func logsWaterAndScheduledSupplement() async throws {
        let repository = WellnessRoutineRepository(file: nil)
        let loggedAt = Date(timeIntervalSince1970: 1_760_000_000)
        let waterRoutine = try WaterRoutine(bottleAmountMillilitres: 650)
        let supplement = try SupplementSchedule(
            name: "User supplement",
            amount: "1",
            unit: "capsule",
            scheduledMinuteOfDay: 480
        )
        try await repository.saveWaterRoutine(waterRoutine)
        try await repository.saveSupplementSchedule(supplement)

        let bottleLog = try await repository.logConfiguredWater(at: loggedAt)
        let customLog = try await repository.logCustomWater(amountMillilitres: 275, at: loggedAt + 60)
        let supplementLog = try await repository.logScheduledSupplement(id: supplement.id, at: loggedAt + 120)

        #expect(bottleLog.amountMillilitres == 650)
        #expect(bottleLog.source == .manualEntry)
        #expect(bottleLog.entryKind == .configuredBottle)
        #expect(customLog.amountMillilitres == 275)
        #expect(customLog.entryKind == .customAmount)
        #expect(supplementLog.scheduleID == supplement.id)
        #expect(supplementLog.scheduleName == "User supplement")
        #expect(try await repository.snapshot().waterLogs == [bottleLog, customLog])
        #expect(try await repository.snapshot().supplementLogs == [supplementLog])
    }

    @Test("AC-1: a retried coach message remains idempotent after reopening the local store")
    func retriesCoachMessageWithoutSuppressingSeparateReports() async throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "coach-intake-\(UUID().uuidString).json")
        let repository = WellnessRoutineRepository(file: file)
        let loggedAt = Date(timeIntervalSince1970: 1_760_000_000)
        let water = try WaterRoutine(bottleAmountMillilitres: 500)
        let supplement = try SupplementSchedule(
            name: "Creatine",
            amount: "1",
            unit: "scoop",
            scheduledMinuteOfDay: 480
        )
        try await repository.saveWaterRoutine(water)
        try await repository.saveSupplementSchedule(supplement)
        let evidence = try await coachRetryEvidence(file: file, supplement: supplement, at: loggedAt)

        #expect(evidence.first.waterLogs.count == 2)
        #expect(evidence.first.supplementLogs.count == 1)
        #expect(evidence.retry.wasAlreadyProcessed)
        #expect(evidence.retry.waterLogs.count == 2)
        #expect(evidence.retry.supplementLogs.count == 1)
        #expect(evidence.separate.waterLogs.count == 2)
        #expect(evidence.retryAfterUndo.wasAlreadyProcessed)
        #expect(evidence.retryAfterUndo.waterLogs.count == 1)
        #expect(evidence.snapshot.waterLogs.count == 3)
        #expect(evidence.snapshot.supplementLogs.count == 2)
        try FileManager.default.removeItem(at: file)
    }

    @Test("AC-1: routine cue follows its moved anchor while preserving its offset")
    func movingAnchorMovesRoutineCues() async throws {
        let originalAnchor = Date(timeIntervalSince1970: 1_760_000_000)
        let cue = try RoutineCue(anchorID: "morning-routine", anchorTime: originalAnchor, offsetMinutes: 15)
        let repository = WellnessRoutineRepository(file: nil)
        let water = try WaterRoutine(bottleAmountMillilitres: 500, cue: cue)
        let supplement = try SupplementSchedule(
            name: "User supplement",
            amount: "1",
            unit: "capsule",
            scheduledMinuteOfDay: 480,
            cue: cue
        )
        try await repository.saveWaterRoutine(water)
        try await repository.saveSupplementSchedule(supplement)

        try await repository.moveRoutineAnchor(id: "morning-routine", to: originalAnchor + 3600)

        let saved = try await repository.snapshot()
        #expect(saved.waterRoutine?.cue?.scheduledTime == cue.scheduledTime + 3600)
        #expect(saved.activeSupplementSchedule?.cue?.scheduledTime == cue.scheduledTime + 3600)
        #expect(saved.activeSupplementSchedule?.cue?.offsetMinutes == 15)
    }

    @Test("AC-1: proposed supplement changes leave the active schedule until approved and preserve history")
    func proposalNeedsApproval() async throws {
        let repository = WellnessRoutineRepository(file: nil)
        let current = try SupplementSchedule(
            name: "Current routine",
            amount: "1",
            unit: "tablet",
            scheduledMinuteOfDay: 540
        )
        let proposed = try SupplementSchedule(
            name: "Updated routine",
            amount: "1",
            unit: "tablet",
            scheduledMinuteOfDay: 600
        )
        let loggedAt = Date(timeIntervalSince1970: 1_760_000_000)
        try await repository.saveSupplementSchedule(current)
        let log = try await repository.logScheduledSupplement(id: current.id, at: loggedAt)
        let proposal = try SupplementChangeProposal(
            currentScheduleID: current.id,
            proposedSchedule: proposed,
            reason: "A user-reviewed routine option.",
            evidence: "Synthetic evidence.",
            uncertainty: "Evidence may not apply to every person.",
            createdAt: loggedAt + 60
        )

        try await repository.propose(proposal)
        #expect(try await repository.snapshot().activeSupplementSchedule == current)
        #expect(try await repository.snapshot().pendingProposal == proposal)

        try await repository.approveProposal(id: proposal.id)

        let saved = try await repository.snapshot()
        #expect(saved.activeSupplementSchedule == proposed)
        #expect(saved.supplementLogs == [log])
        #expect(saved.pendingProposal == nil)
    }

    @Test("Water and supplement logs keep their provenance after an approved schedule change and reopen")
    func historyPersistsAcrossScheduleChange() async throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "wellness-routines-\(UUID().uuidString).json")
        let repository = WellnessRoutineRepository(file: file)
        let loggedAt = Date(timeIntervalSince1970: 1_760_000_000)
        let water = try WaterRoutine(bottleAmountMillilitres: 700)
        let current = try SupplementSchedule(
            name: "Current routine",
            amount: "2",
            unit: "g",
            scheduledMinuteOfDay: 510
        )
        let proposed = try SupplementSchedule(
            name: "Updated routine",
            amount: "1",
            unit: "g",
            scheduledMinuteOfDay: 570
        )
        try await repository.saveWaterRoutine(water)
        try await repository.saveSupplementSchedule(current)
        let waterLog = try await repository.logConfiguredWater(at: loggedAt)
        let supplementLog = try await repository.logScheduledSupplement(id: current.id, at: loggedAt + 1)
        let proposal = try SupplementChangeProposal(
            currentScheduleID: current.id,
            proposedSchedule: proposed,
            reason: "A reviewed adjustment.",
            evidence: "Synthetic evidence.",
            uncertainty: "Uncertainty remains.",
            createdAt: loggedAt + 2
        )
        try await repository.propose(proposal)
        try await repository.approveProposal(id: proposal.id)

        let reopened = try await WellnessRoutineRepository(file: file).snapshot()
        #expect(reopened.waterLogs == [waterLog])
        #expect(reopened.waterLogs.first?.entryKind == .configuredBottle)
        #expect(reopened.waterLogs.first?.source == .manualEntry)
        #expect(reopened.supplementLogs == [supplementLog])
        #expect(reopened.supplementLogs.first?.scheduleName == "Current routine")
        #expect(reopened.activeSupplementSchedule == proposed)
        try FileManager.default.removeItem(at: file)
    }

    @Test("Deleting a water log can be undone without removing other entries")
    func deletionCanBeUndone() async throws {
        let repository = WellnessRoutineRepository(file: nil)
        try await repository.saveWaterRoutine(WaterRoutine(bottleAmountMillilitres: 500))
        let timestamp = Date(timeIntervalSince1970: 1_760_000_000)
        let configured = try await repository.logConfiguredWater(at: timestamp)
        let custom = try await repository.logCustomWater(amountMillilitres: 250, at: timestamp + 1)

        try await repository.deleteWaterLog(id: configured.id)
        #expect(try await repository.snapshot().waterLogs == [custom])

        try await repository.restoreWaterLog(configured)
        #expect(try await repository.snapshot().waterLogs == [custom, configured])
    }
}

private struct CoachRetryEvidence {
    let first: CoachWellnessLogResult
    let retry: CoachWellnessLogResult
    let retryAfterUndo: CoachWellnessLogResult
    let separate: CoachWellnessLogResult
    let snapshot: WellnessRoutineSnapshot
}

private func coachRetryEvidence(
    file: URL,
    supplement: SupplementSchedule,
    at loggedAt: Date
) async throws -> CoachRetryEvidence {
    let messageID = UUID()
    let repository = WellnessRoutineRepository(file: file)
    let first = try await repository.logCoachReportedIntake(
        messageID: messageID,
        waterBottleCount: 2,
        customWaterAmountMillilitres: nil,
        supplementScheduleID: supplement.id,
        at: loggedAt
    )
    let retry = try await WellnessRoutineRepository(file: file).logCoachReportedIntake(
        messageID: messageID,
        waterBottleCount: 2,
        customWaterAmountMillilitres: nil,
        supplementScheduleID: supplement.id,
        at: loggedAt
    )
    try await repository.deleteWaterLog(id: first.waterLogs[0].id)
    let retryAfterUndo = try await WellnessRoutineRepository(file: file).logCoachReportedIntake(
        messageID: messageID,
        waterBottleCount: 2,
        customWaterAmountMillilitres: nil,
        supplementScheduleID: supplement.id,
        at: loggedAt
    )
    let separate = try await repository.logCoachReportedIntake(
        messageID: UUID(),
        waterBottleCount: 2,
        customWaterAmountMillilitres: nil,
        supplementScheduleID: supplement.id,
        at: loggedAt
    )
    let snapshot = try await repository.snapshot()
    return CoachRetryEvidence(
        first: first,
        retry: retry,
        retryAfterUndo: retryAfterUndo,
        separate: separate,
        snapshot: snapshot
    )
}
