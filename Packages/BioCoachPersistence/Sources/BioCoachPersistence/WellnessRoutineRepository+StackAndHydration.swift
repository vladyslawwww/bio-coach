public import BioCoachDomain
public import Foundation

public extension WellnessRoutineRepository {
    func logBeverage(
        amountMillilitres: Int,
        kind: BeverageKind,
        at date: Date
    ) throws -> WaterIntakeLog {
        try withFileLock {
            let current = try read()
            let log = try WaterIntakeLog(
                amountMillilitres: amountMillilitres,
                beverageKind: kind,
                loggedAt: date,
                entryKind: .customAmount
            )
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                supplementStack: current.supplementStack,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs + [log],
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
            return log
        }
    }

    func updateDailyWaterGoal(millilitres: Int) throws -> WaterRoutine {
        try withFileLock {
            let current = try read()
            let bottle = current.waterRoutine?.bottleAmountMillilitres ?? WaterRoutine
                .defaultBottleMillilitres
            let updated = try WaterRoutine(
                bottleAmountMillilitres: bottle,
                dailyGoalMillilitres: millilitres,
                cue: current.waterRoutine?.cue
            )
            try write(WellnessRoutineSnapshot(
                waterRoutine: updated,
                activeSupplementSchedule: current.activeSupplementSchedule,
                supplementStack: current.supplementStack,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
            return updated
        }
    }

    func configureWaterGoal(
        bottleAmountMillilitres: Int,
        dailyBottleGoal: Int
    ) throws -> WaterRoutine {
        try withFileLock {
            let current = try read()
            let updated = try WaterRoutine(
                bottleAmountMillilitres: bottleAmountMillilitres,
                dailyBottleGoal: dailyBottleGoal,
                cue: current.waterRoutine?.cue
            )
            try write(WellnessRoutineSnapshot(
                waterRoutine: updated,
                activeSupplementSchedule: current.activeSupplementSchedule,
                supplementStack: current.supplementStack,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
            return updated
        }
    }

    func saveSupplementStackItem(_ schedule: SupplementSchedule) throws {
        try withFileLock {
            let current = try read()
            var updatedStack = current.allSupplements.filter { $0.id != schedule.id }
            updatedStack.append(schedule)
            let active: SupplementSchedule? = if
                current.activeSupplementSchedule?.id == schedule.id
                || current.activeSupplementSchedule == nil
            {
                schedule
            } else {
                current.activeSupplementSchedule
            }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: active,
                supplementStack: updatedStack,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }

    func deleteSupplementStackItem(id: UUID) throws {
        try withFileLock {
            let current = try read()
            let updatedStack = current.allSupplements.filter { $0.id != id }
            let nextActive: SupplementSchedule? = if current.activeSupplementSchedule?.id == id {
                updatedStack.first
            } else {
                current.activeSupplementSchedule
            }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: nextActive,
                supplementStack: updatedStack,
                pendingProposal: current.activeSupplementSchedule?.id == id ? nil : current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
        }
    }

    func logAllDueSupplements(on date: Date, calendar: Calendar) throws -> [SupplementIntakeLog] {
        try logDueSupplements(
            for: Set(SupplementTimingSlot.allCases),
            on: date,
            calendar: calendar
        )
    }

    func logDueSupplements(
        for slots: Set<SupplementTimingSlot>,
        on date: Date,
        calendar: Calendar
    ) throws -> [SupplementIntakeLog] {
        try withFileLock {
            let current = try read()
            let stack = current.allSupplements.filter { slots.contains($0.timingSlot) }
            guard !stack.isEmpty else { return [] }
            let takenIDs = Set(current.supplementLogs.compactMap { log -> UUID? in
                calendar.isDate(log.loggedAt, inSameDayAs: date) ? log.scheduleID : nil
            })
            var created: [SupplementIntakeLog] = []
            for item in stack where !takenIDs.contains(item.id) {
                try created.append(SupplementIntakeLog(
                    scheduleID: item.id,
                    scheduleName: item.name,
                    amount: item.amount,
                    unit: item.unit,
                    productLabel: item.productLabel,
                    loggedAt: date
                ))
            }
            guard !created.isEmpty else { return [] }
            try write(WellnessRoutineSnapshot(
                waterRoutine: current.waterRoutine,
                activeSupplementSchedule: current.activeSupplementSchedule,
                supplementStack: current.supplementStack,
                pendingProposal: current.pendingProposal,
                waterLogs: current.waterLogs,
                supplementLogs: current.supplementLogs + created,
                pendingPauseProposal: current.pendingPauseProposal,
                routinePause: current.routinePause
            ))
            return created
        }
    }
}
