import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachToolCatalog {
    static let newSetEquipmentFields = [
        "gym_id": prop("string", "Gym ID from get_gym_profiles"),
        "machine_id": prop("string", "Machine ID within the gym"),
        "exercise_id": prop("string", "Optional saved exercise ID"),
    ]

    static let setObservationFields = [
        "category": prop("string", "bodyweight, freeWeight, machine, or resistanceBand"),
        "rpe": prop("integer", "Reported exertion from 0 to 10"),
        "tempo": prop("string", "Reported rep tempo"),
        "side": prop("string", "left, right, or both"),
        "actual_rest_seconds": prop("integer", "Actual rest before the set"),
        "superset_group": prop("string", "Group label for related sets"),
        "pain": prop("integer", "Reported discomfort from 0 to 10"),
        "machine_settings": .object([
            "type": .string("object"),
            "additionalProperties": .object(["type": .string("string")]),
        ]),
    ]
}

extension BioCoachAppToolExecutor {
    func setDetails(
        _ args: [String: BYOKJSONValue],
        name: String,
        machine: GymMachineProfile? = nil,
        venue: TrainingVenueProfile? = nil,
        prior: TrainingSetDetails? = nil
    ) throws -> TrainingSetDetails {
        let category = args["category"]?.stringValue.flatMap(TrainingExerciseCategory.init(rawValue:))
        let settings = args["machine_settings"]?.objectValue?.compactMapValues(\.stringValue)
        let side = args["side"]?.stringValue
        guard
            args["category"] == nil || category != nil,
            args["machine_settings"] == nil || settings?.count == args["machine_settings"]?.objectValue?.count
            && settings != nil,
            side == nil || ["left", "right", "both"].contains(side ?? "")
        else { throw DomainValidationError.emptyExerciseName }
        let stored = trainingStore.state.venuePreferences.exerciseLibrary?.first {
            $0.id == args["exercise_id"]?.stringValue || $0.name.caseInsensitiveCompare(name) == .orderedSame
        }
        let match = ExerciseCatalog.match(name: name)
        let details = TrainingSetDetails(
            category: machine != nil ? .machine
                : category ?? prior?.category ?? stored?.exerciseCategory ?? match
                .map { .init(equipment: $0.equipment) },
            machineName: machine?.name ?? prior?.machineName,
            gymName: venue?.name ?? prior?.gymName,
            machineSettings: settings ?? prior?.machineSettings ?? machine?.settings,
            rpe: args["rpe"]?.intValue ?? prior?.rpe,
            tempo: gymText(args["tempo"]) ?? prior?.tempo,
            side: side ?? prior?.side,
            restSeconds: args["actual_rest_seconds"]?.intValue ?? prior?.restSeconds,
            supersetGroup: gymText(args["superset_group"]) ?? prior?.supersetGroup,
            pain: args["pain"]?.intValue ?? prior?.pain
        )
        try details.validate()
        return details
    }
}
