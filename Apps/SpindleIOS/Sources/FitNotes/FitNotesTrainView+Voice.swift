import SpindleDomain
import SwiftUI

extension FitNotesTrainView {
    var isCovered: Bool {
        showAddExercise || showRoutines || showDatePicker || activeExercise != nil
    }

    func sayASet() {
        voiceNotice = nil
        voice.toggle(vocabulary: trainingStore.voiceVocabulary) { hear($0) }
    }

    /// Opens the named exercise with what was said filled in. An unclear name opens the picker to choose
    /// from.
    private func hear(_ text: String) {
        let said = SpokenSet(text)
        guard !isCovered else {
            voiceNotice = "Heard “\(text)”, but another screen was open, so nothing was filled in."
            return
        }
        guard !said.exercise.isEmpty else {
            voiceNotice = "Heard “\(text)”. Say the exercise too, such as “bench 80 for 8”."
            return
        }
        guard let named = ExerciseCatalog.exercise(spoken: said.exercise, own: trainingStore.ownExercises)
        else {
            saidSet = said
            showAddExercise = true
            return
        }
        let key = FitNotesDayGrouper.normalizedKey(name: named.name, id: named.id)
        let planned = groups.first {
            FitNotesDayGrouper.normalizedKey(name: $0.exerciseName, id: $0.exerciseID) == key
        }
        var selection = planned.map(FitNotesExerciseSelection.init(group:)) ?? fitNotes.adding(
            FitNotesExerciseSelection(
                name: named.name, exerciseID: named.id, loadKg: nil, reps: nil, restSeconds: nil
            )
        )
        selection.said = said
        activeExercise = selection
    }
}

extension FitNotesExerciseSelection {
    init(group: FitNotesExerciseGroup) {
        self.init(
            name: group.exerciseName,
            exerciseID: group.exerciseID,
            loadKg: group.defaultLoadKg,
            reps: group.defaultReps,
            restSeconds: group.restSeconds
        )
    }
}
