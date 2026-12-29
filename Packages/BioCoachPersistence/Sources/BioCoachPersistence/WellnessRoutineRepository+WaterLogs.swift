public import BioCoachDomain
public import Foundation

public extension WellnessRoutineRepository {
    func logConfiguredWater(at date: Date) throws -> WaterIntakeLog {
        try withFileLock {
            let current = try read()
            guard let routine = current.waterRoutine
            else { throw DomainValidationError.waterRoutineNotConfigured }
            let log = try WaterIntakeLog(
                amountMillilitres: routine.bottleAmountMillilitres,
                loggedAt: date,
                entryKind: .configuredBottle
            )
            try append(log, to: current)
            return log
        }
    }

    func logCustomWater(amountMillilitres: Int, at date: Date) throws -> WaterIntakeLog {
        try withFileLock {
            let current = try read()
            let log = try WaterIntakeLog(
                amountMillilitres: amountMillilitres,
                loggedAt: date,
                entryKind: .customAmount
            )
            try append(log, to: current)
            return log
        }
    }

    func updateWaterLog(_ log: WaterIntakeLog) throws {
        try withFileLock {
            let current = try read()
            guard current.waterLogs.contains(where: { $0.id == log.id }) else { return }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs.map { $0.id == log.id ? log : $0 },
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }

    func deleteWaterLog(id: UUID) throws {
        try withFileLock {
            let current = try read()
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs.filter { $0.id != id },
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }

    func restoreWaterLog(_ log: WaterIntakeLog) throws {
        try withFileLock {
            let current = try read()
            guard !current.waterLogs.contains(where: { $0.id == log.id }) else { return }
            try append(log, to: current)
        }
    }

    private func append(_ log: WaterIntakeLog, to current: WellnessRoutineSnapshot) throws {
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: current.activeSupplementSchedule,
            pendingProposal: current.pendingProposal,
            waterLogs: current.waterLogs + [log],
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }
}
