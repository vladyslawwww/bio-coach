import BioCoachDomain
import SwiftUI

extension FitNotesExerciseSheet {
    func seedInitialInputs() {
        guard !didSeedInputs else { return }
        didSeedInputs = true
        restSeconds = initialRestSeconds ?? fitNotes.trainingStyle.defaultRestSeconds
        if let lastToday = todayEntries.last?.loggedSet {
            loadKg = lastToday.loadKg
            reps = lastToday.reps
            rir = lastToday.rir
        } else {
            seedFromTargetOrHistory()
        }
    }

    private func seedFromTargetOrHistory() {
        if let target = exerciseGroup?.target {
            loadKg = target.defaultLoadKg ?? lastPriorSession?.sets.last?.loadKg ?? 20
            reps = target.defaultReps
            rir = target.targetRIR ?? fitNotes.trainingStyle.preferredRIR
            return
        }
        if
            let lastPrior = lastPriorSession?.sets.last(where: { !$0.isWarmup })
            ?? lastPriorSession?.sets.last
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
