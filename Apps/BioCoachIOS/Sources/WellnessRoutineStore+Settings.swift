import BioCoachDomain
import BioCoachPersistence
import Foundation

extension WellnessRoutineStore {
    func refresh() async {
        do {
            snapshot = try await repository.snapshot()
        } catch {
            status = "Could not load your saved routine."
        }
    }

    func saveWaterRoutine(amountMillilitres: Int, cue: RoutineCue?) async {
        do {
            try await repository.saveWaterRoutine(WaterRoutine(
                bottleAmountMillilitres: amountMillilitres,
                cue: cue
            ))
            await refresh()
            status = "Bottle amount saved."
        } catch {
            status = "Enter a water amount greater than zero."
        }
    }

    func saveSupplementSchedule(
        name: String,
        amount: String,
        unit: String,
        scheduledMinuteOfDay: Int,
        cue: RoutineCue?
    ) async {
        do {
            let schedule = try SupplementSchedule(
                name: name,
                amount: amount,
                unit: unit,
                scheduledMinuteOfDay: scheduledMinuteOfDay,
                cue: cue
            )
            try await repository.saveSupplementSchedule(schedule)
            await refresh()
            status = "Supplement schedule saved."
        } catch {
            status = "Check the supplement name, amount, unit, and time."
        }
    }
}
