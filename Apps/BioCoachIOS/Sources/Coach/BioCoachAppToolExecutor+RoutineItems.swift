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
            return WorkoutRoutineExercise(
                exerciseName: exName,
                defaultSets: obj["sets"]?.intValue ?? 3,
                defaultReps: obj["reps"]?.intValue ?? style.repRangeMax,
                defaultLoadKg: obj["load_kg"]?.doubleValue,
                restSeconds: obj["rest_seconds"]?.intValue ?? style.defaultRestSeconds,
                maximumReps: obj["max_reps"]?.intValue,
                targetRIR: obj["target_rir"]?.intValue,
                coachingCue: obj["cue"]?.stringValue ?? prior?.coachingCue,
                demoImage: image,
                demoSource: source,
                demoVideo: video
            )
        }
    }
}
