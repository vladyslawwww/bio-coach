import BioCoachDomain
import SwiftUI

extension TrainingWorkoutEditorView {
    var shortenSection: some View {
        Section("Shorten this session") {
            Text("How much time remains? Keep your logged sets and choose the unfinished exercises to fit.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Stepper(value: remainingMinutesBinding, in: 0 ... 60) {
                LabeledContent("Time remaining") {
                    Text("\(remainingMinutes) min")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingRemainingMinutesStepper)
            .disabled(store.state.draft.isShortened)
            if !store.state.draft.isShortened {
                TextField("Exercises left, in priority order", text: $plannedExerciseNames)
                    .textInputAutocapitalization(.words)
                    .accessibilityIdentifier(AccessibilityID.trainingRemainingExercisesField)
                shortenAction
            }
            shortenedRemainder
        }
    }

    private var shortenAction: some View {
        Button("Show revised remainder") {
            let names = plannedExerciseNames
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let target = store.state.draft.activeTarget ?? TrainingSetTarget(
                loadKg: store.state.draft.loadKg,
                reps: store.state.draft.reps,
                sets: 3
            )
            let plan = names.map { name in
                TrainingExercisePlan(exerciseName: name, target: target, minutesPerSet: 3)
            }
            store.shortenWorkout(remainingMinutes: remainingMinutes, plannedExercises: plan)
        }
        .buttonStyle(.bordered)
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingShortenButton)
    }

    @ViewBuilder
    private var shortenedRemainder: some View {
        if store.state.draft.isShortened {
            if store.state.draft.revisedRemainder.isEmpty {
                Text("No additional work fits. Your logged sets are kept.")
                    .font(.callout)
                    .accessibilityIdentifier(AccessibilityID.trainingRevisedRemainder)
            } else {
                Text("Revised remainder · \(store.state.draft.remainingTimeMinutes ?? 0) min")
                    .font(.headline)
                ForEach(store.state.draft.revisedRemainder, id: \.exerciseName) { exercise in
                    LabeledContent(exercise.exerciseName, value: "\(exercise.sets) sets")
                }
                .accessibilityIdentifier(AccessibilityID.trainingRevisedRemainder)
            }
        }
    }

    private var remainingMinutesBinding: Binding<Int> {
        Binding(
            get: { store.state.draft.remainingTimeMinutes ?? remainingMinutes },
            set: { remainingMinutes = $0 }
        )
    }
}
