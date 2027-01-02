import SpindleDomain
import SwiftUI

extension FitNotesExerciseSheet {
    func seedInitialInputs() {
        guard !didSeedInputs else { return }
        didSeedInputs = true
        let lastMatchingSet = todayEntries.last { matchesSelectedEquipment($0.loggedSet) }?.loggedSet
        seedEquipment(from: lastMatchingSet)
        restSeconds = initialRestSeconds ?? fitNotes.trainingStyle.defaultRestSeconds
        if let lastToday = lastMatchingSet {
            loadKg = lastToday.loadKg
            reps = lastToday.reps
            rir = lastToday.rir
        } else {
            seedFromTargetOrHistory()
            if category == .bodyweight, initialLoadKg == nil, lastPriorSession == nil {
                loadKg = 0
            }
        }
        if let said = equipment?.said {
            fill(with: said)
        }
    }

    private func matchesSelectedEquipment(_ set: ExerciseSetLog) -> Bool {
        guard let equipment else { return true }
        return set.venueID == (equipment.gymID ?? gymPreferences.defaultVenueID)
            && set.machineID == equipment.machineID
            && (equipment.category == nil || set.trainingDetails?.category == equipment.category)
    }

    private func seedFromTargetOrHistory() {
        if let target = exerciseGroup?.target {
            loadKg = target.defaultLoadKg ?? lastPriorSession?.sets.last(where: matchesSelectedEquipment)?
                .loadKg ?? 20
            reps = target.defaultReps
            rir = target.targetRIR ?? fitNotes.trainingStyle.preferredRIR
            return
        }
        if
            let lastPrior = lastPriorSession?.sets
                .last(where: { !$0.isWarmup && matchesSelectedEquipment($0) })
                ?? lastPriorSession?.sets.last(where: matchesSelectedEquipment)
        {
            loadKg = lastPrior.loadKg
            reps = lastPrior.reps
            rir = lastPrior.rir
            return
        }
        loadKg = initialLoadKg ?? 20
        reps = initialReps ?? fitNotes.trainingStyle.repRangeMax
        rir = fitNotes.trainingStyle.preferredRIR
    }
}
