import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func routineItems(
        _ rawList: [BYOKJSONValue],
        previous: WorkoutRoutine?
    ) -> [WorkoutRoutineExercise] {
        let style = fitNotes.trainingStyle
        return rawList.compactMap { entry in
            guard let obj = entry.objectValue, let exName = obj["name"]?.stringValue else { return nil }
            let prior = previous?.exercises.first { $0.exerciseName == exName }
            let video = obj["video"]?.stringValue ?? prior?.demoVideo
            let image = obj["image"]?.stringValue ?? prior?.demoImage
            let source = image.flatMap { $0 == prior?.demoImage ? prior?.demoSource : researchImages[$0] }
            guard
                video == prior?.demoVideo || video.flatMap({ verifiedVideos[$0] }) == exName,
                image == nil || source != nil,
                !exName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let category = obj["category"]?.stringValue
                .flatMap(TrainingStylePreferences.Category.init(rawValue:))
            let preset = style.prescription(for: category)
            let defaultReps = category == nil ? preset.maxReps : preset.minReps
            return WorkoutRoutineExercise(
                exerciseName: exName,
                defaultSets: obj["sets"]?.intValue ?? 3,
                defaultReps: obj["reps"]?.intValue ?? prior?.defaultReps ?? defaultReps,
                defaultLoadKg: obj["load_kg"]?.doubleValue ?? prior?.defaultLoadKg,
                restSeconds: obj["rest_seconds"]?.intValue ?? prior?.restSeconds ?? preset.restSeconds,
                maximumReps: obj["max_reps"]?.intValue ?? prior?.maximumReps ?? category
                    .map { _ in preset.maxReps },
                targetRIR: obj["target_rir"]?.intValue ?? prior?.targetRIR ?? preset.rir,
                coachingCue: obj["cue"]?.stringValue ?? prior?.coachingCue,
                demoImage: image,
                demoSource: source,
                demoVideo: video
            )
        }
    }
}
