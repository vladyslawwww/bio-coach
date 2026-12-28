public import BioCoachDomain
public import Foundation

public extension WellnessRoutineRepository {
    func logCaffeine(
        milligrams: Int,
        source: CaffeineSource,
        customSourceLabel: String?,
        loggedAt: Date,
        notes: String?
    ) throws -> CaffeineIntakeLog {
        try withFileLock {
            let current = try read()
            let log = try CaffeineIntakeLog(
                milligrams: milligrams,
                source: source,
                customSourceLabel: customSourceLabel,
                loggedAt: loggedAt,
                notes: notes
            )
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                supplementStack: current.supplementStack,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                caffeineLogs: current.allCaffeineLogs + [log],
                caffeinePolicy: current.caffeinePolicy,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
            return log
        }
    }

    func deleteCaffeineLog(id: UUID) throws {
        try withFileLock {
            let current = try read()
            let remaining = current.allCaffeineLogs.filter { $0.id != id }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                supplementStack: current.supplementStack,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                caffeineLogs: remaining,
                caffeinePolicy: current.caffeinePolicy,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }

    func restoreCaffeineLog(_ log: CaffeineIntakeLog) throws {
        try withFileLock {
            let current = try read()
            guard !current.allCaffeineLogs.contains(where: { $0.id == log.id }) else { return }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                supplementStack: current.supplementStack,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                caffeineLogs: current.allCaffeineLogs + [log],
                caffeinePolicy: current.caffeinePolicy,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }

    func saveCaffeinePolicy(_ policy: CaffeinePolicy) throws {
        try withFileLock {
            let current = try read()
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                supplementStack: current.supplementStack,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                caffeineLogs: current.caffeineLogs,
                caffeinePolicy: policy,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }
}
