import SpindleDomain
import SwiftUI

struct FitNotesRoutineTargetEditor: View {
    @Binding var item: WorkoutRoutineExercise

    var body: some View {
        DisclosureGroup {
            Stepper("Working sets: \(item.defaultSets)", value: binding(\.defaultSets), in: 1 ... 12)
            Stepper("Rep minimum: \(item.defaultReps)", value: binding(\.defaultReps), in: 1 ... 100)
            Stepper("Rep maximum: \(repCeiling)", value: binding(\.maximumReps), in: item.defaultReps ... 100)
            Picker("Reps in reserve", selection: binding(\.targetRIR)) {
                Text("Any").tag(-1)
                ForEach(0 ... 10, id: \.self) { Text(String($0)).tag($0) }
            }
            Stepper("Rest: \(item.restSeconds)s", value: binding(\.restSeconds), in: 15 ... 600, step: 15)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.exerciseName).font(.subheadline.weight(.semibold))
                Text(summary).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
            }
        }
    }

    private var repCeiling: Int {
        item.maximumReps ?? item.defaultReps
    }

    private var summary: String {
        let reps = repCeiling == item.defaultReps ? "\(repCeiling)" : "\(item.defaultReps)–\(repCeiling)"
        return "\(item.defaultSets) sets × \(reps) reps · \(item.restSeconds)s rest"
    }

    private func binding(_ key: KeyPath<WorkoutRoutineExercise, Int>) -> Binding<Int> {
        Binding(get: { item[keyPath: key] }, set: { update(key, to: $0) })
    }

    private func binding(_ key: KeyPath<WorkoutRoutineExercise, Int?>) -> Binding<Int> {
        let fallback = key == \.maximumReps ? repCeiling : -1
        return Binding(get: { item[keyPath: key] ?? fallback }, set: { update(key, to: $0) })
    }

    private func update(_ key: PartialKeyPath<WorkoutRoutineExercise>, to value: Int) {
        item = WorkoutRoutineExercise(
            id: item.id,
            exerciseName: item.exerciseName,
            exerciseID: item.exerciseID,
            muscleGroup: item.muscleGroup,
            defaultSets: key == \.defaultSets ? value : item.defaultSets,
            defaultReps: key == \.defaultReps ? value : item.defaultReps,
            defaultLoadKg: item.defaultLoadKg,
            restSeconds: key == \.restSeconds ? value : item.restSeconds,
            maximumReps: key == \.maximumReps ? value : item.maximumReps,
            targetRIR: key == \.targetRIR ? (value >= 0 ? value : nil) : item.targetRIR,
            coachingCue: item.coachingCue,
            demoImage: item.demoImage,
            demoSource: item.demoSource,
            demoVideo: item.demoVideo
        )
    }
}
