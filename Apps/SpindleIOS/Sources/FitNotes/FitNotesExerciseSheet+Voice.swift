import SpindleDomain

extension FitNotesExerciseSheet {
    func sayTheSet() {
        voiceNotice = nil
        voice.toggle(vocabulary: trainingStore.voiceVocabulary) { hear($0) }
    }

    private func hear(_ text: String) {
        let said = SpokenSet(text)
        if
            let other = ExerciseCatalog.exercise(spoken: said.exercise, own: trainingStore.ownExercises),
            FitNotesDayGrouper.normalizedKey(name: other.name, id: other.id)
            != FitNotesDayGrouper.normalizedKey(name: exerciseName, id: exerciseID)
        {
            voiceNotice = "That sounded like \(other.name), so nothing was filled in."
            return
        }
        guard said.heard != nil else {
            voiceNotice = "Heard “\(text)”. Say the weight and reps, such as “80 for 8”."
            return
        }
        fill(with: said)
    }

    /// Changes only what was said. The rest keeps its value, so the notice repeats what was heard.
    func fill(with said: SpokenSet) {
        loadKg = said.loadKg ?? loadKg
        reps = said.reps ?? reps
        rir = said.rir.map { min($0, 5) } ?? rir
        isWarmup = said.isWarmup
        voiceNotice = said.heard.map { "Heard \($0). Check it, then log the set." }
    }
}
