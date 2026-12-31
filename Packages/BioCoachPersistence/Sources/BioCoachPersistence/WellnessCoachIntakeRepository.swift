public import BioCoachDomain
public import Foundation

public struct CoachWellnessLogResult: Equatable, Sendable {
    public let waterLogs: [WaterIntakeLog]
    public let supplementLogs: [SupplementIntakeLog]
    public let wasAlreadyProcessed: Bool

    public init(
        waterLogs: [WaterIntakeLog],
        supplementLogs: [SupplementIntakeLog],
        wasAlreadyProcessed: Bool
    ) {
        self.waterLogs = waterLogs
        self.supplementLogs = supplementLogs
        self.wasAlreadyProcessed = wasAlreadyProcessed
    }
}

public extension WellnessRoutineRepository {
    func logScheduledSupplement(id: UUID, at date: Date) throws -> SupplementIntakeLog {
        try withFileLock {
            let current = try read()
            guard let schedule = current.allSupplements.first(where: { $0.id == id }) else {
                throw DomainValidationError.supplementScheduleNotConfigured
            }
            let log = try SupplementIntakeLog(
                scheduleID: schedule.id,
                scheduleName: schedule.name,
                amount: schedule.amount,
                unit: schedule.unit,
                productLabel: schedule.productLabel,
                loggedAt: date
            )
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs + [log],
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
            return log
        }
    }

    func logCoachReportedIntake(
        messageID: UUID,
        waterBottleCount: Int,
        customWaterAmountMillilitres: Int?,
        supplementScheduleID: UUID?,
        at date: Date
    ) throws -> CoachWellnessLogResult {
        try withFileLock {
            let current = try read()
            let receipts = current.coachMessageReceipts ?? []
            if let receipt = receipts.first(where: { $0.messageID == messageID }) {
                let waterLogs = current.waterLogs.filter { receipt.waterLogIDs.contains($0.id) }
                let supplementLogs = current.supplementLogs
                    .filter { receipt.supplementLogIDs.contains($0.id) }
                return CoachWellnessLogResult(
                    waterLogs: waterLogs,
                    supplementLogs: supplementLogs,
                    wasAlreadyProcessed: true
                )
            }
            guard waterBottleCount >= 0
            else { throw DomainValidationError.nonPositiveAmount(waterBottleCount) }
            let waterLogs = try makeWaterLogs(
                count: waterBottleCount,
                customAmount: customWaterAmountMillilitres,
                routine: current.waterRoutine,
                at: date
            )
            let supplementLogs = try makeSupplementLogs(id: supplementScheduleID, snapshot: current, at: date)
            guard !waterLogs.isEmpty || !supplementLogs.isEmpty else {
                return CoachWellnessLogResult(waterLogs: [], supplementLogs: [], wasAlreadyProcessed: false)
            }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs + waterLogs,
                supplementLogs: current.supplementLogs + supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause,
                coachMessageReceipts: receipts + [WellnessCoachMessageReceipt(
                    messageID: messageID,
                    waterLogIDs: waterLogs.map(\.id),
                    supplementLogIDs: supplementLogs.map(\.id)
                )]
            ))
            return CoachWellnessLogResult(
                waterLogs: waterLogs,
                supplementLogs: supplementLogs,
                wasAlreadyProcessed: false
            )
        }
    }

    private func makeWaterLogs(
        count: Int,
        customAmount: Int?,
        routine: WaterRoutine?,
        at date: Date
    ) throws -> [WaterIntakeLog] {
        var logs: [WaterIntakeLog] = []
        if count > 0 {
            guard let routine else { throw DomainValidationError.waterRoutineNotConfigured }
            for _ in 0 ..< count {
                try logs.append(WaterIntakeLog(
                    amountMillilitres: routine.bottleAmountMillilitres,
                    loggedAt: date,
                    entryKind: .configuredBottle
                ))
            }
        }
        if let customAmount {
            try logs.append(WaterIntakeLog(
                amountMillilitres: customAmount,
                loggedAt: date,
                entryKind: .customAmount
            ))
        }
        return logs
    }

    private func makeSupplementLogs(
        id: UUID?,
        snapshot: WellnessRoutineSnapshot,
        at date: Date
    ) throws -> [SupplementIntakeLog] {
        guard let id else { return [] }
        guard let schedule = snapshot.allSupplements.first(where: { $0.id == id }) else {
            throw DomainValidationError.supplementScheduleNotConfigured
        }
        return try [SupplementIntakeLog(
            scheduleID: schedule.id,
            scheduleName: schedule.name,
            amount: schedule.amount,
            unit: schedule.unit,
            productLabel: schedule.productLabel,
            loggedAt: date
        )]
    }
}
