import SpindleDomain

extension FitNotesExerciseSheet {
    func sayTheSet() {
        voiceNotice = nil
        voice.toggle(vocabulary: trainingStore.voiceVocabulary) { hear($0) }
    }

    private func hear(_ text: String) {
        let said = SpokenSet(text)
        if !said.exercise.isEmpty {
            // Words that are not this exercise may be another one, or change what the numbers mean.
            let named = ExerciseCatalog.exercise(spoken: said.exercise, own: trainingStore.ownExercises)
            guard
                let named, FitNotesDayGrouper.normalizedKey(name: named.name, id: named.id)
                == FitNotesDayGrouper.normalizedKey(name: exerciseName, id: exerciseID)
            else {
                voiceNotice = "Heard “\(named?.name ?? said.exercise)”, which is not \(exerciseName), so "
                    + "nothing was filled in. Say only the weight and reps."
                return
            }
        }
        guard said.heard != nil else {
            voiceNotice = "Heard “\(text)”. Say the weight and reps, such as “80 for 8”."
            return
        }
        fill(with: said)
    }

    /// Changes only what was said. The rest keeps its value, so the notice repeats what was heard.
    func fill(with said: SpokenSet) {
        guard let heard = said.heard else {
            voiceNotice = "No weight or reps were heard, so nothing was filled in."
            return
        }
        loadKg = said.loadKg ?? loadKg
        reps = said.reps ?? reps
        rir = said.rir ?? rir
        isWarmup = said.isWarmup || isWarmup
        voiceNotice = "Heard \(heard). Check it, then log the set."
    }
}
