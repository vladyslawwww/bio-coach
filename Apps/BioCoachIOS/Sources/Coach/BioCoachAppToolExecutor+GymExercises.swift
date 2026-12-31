import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func saveGymExercise(
        _ args: [String: BYOKJSONValue],
        in prefs: inout TrainingVenuePreferences
    ) -> String? {
        guard
            let name = gymText(args["name"]), let primary = gymText(args["primary_muscle"]),
            let movement = args["movement"]?.stringValue.flatMap(TrainingCoverageGroup.init(rawValue:)),
            let category = args["category"]?.stringValue.flatMap(TrainingExerciseCategory.init(rawValue:)),
            let equipment = gymList(args["equipment"]), let cues = gymList(args["cues"]),
            let secondary = gymList(args["secondary_muscles"])
        else { return nil }
        let id = args["id"]?.stringValue ?? TrainingExerciseIdentity.id(for: name)
        let old = prefs.exerciseLibrary?.first { $0.id == id }
        let increment = args["load_increment_kg"]?.doubleValue
            ?? old?.loadIncrementKg ?? (category == .bodyweight ? 0 : 2.5)
        guard !id.isEmpty, id.count <= 120, increment.isFinite, increment >= 0 else { return nil }
        let exercise = TrainingExerciseDefinition(
            id: id,
            name: name,
            primaryMuscle: primary,
            secondaryMuscles: args["secondary_muscles"] == nil ? old?.secondaryMuscles ?? [] : secondary,
            equipment: args["equipment"] == nil ? old?.equipment ?? [] : equipment,
            cues: args["cues"] == nil ? old?.cues ?? [] : cues,
            stimulus: movement,
            loadType: category == .bodyweight ? .bodyweight : .externalLoad,
            loadEntry: old?.loadEntry ?? .total,
            loadIncrementKg: increment,
            verifiedDemoURL: old?.name == name ? old?.verifiedDemoURL : nil,
            category: category
        )
        var library = TrainingExerciseLibrary(exercises: prefs.exerciseLibrary ?? [])
        library.save(exercise)
        guard library.exercises.contains(exercise) else { return nil }
        prefs.exerciseLibrary = library.exercises
        return id
    }

    func gymSubstitutions(
        _ call: BYOKToolCall, preferences: TrainingVenuePreferences
    ) -> BYOKToolExecutionOutcome {
        let args = call.arguments
        let gymID = args["gym_id"]?.stringValue ?? preferences.defaultVenueID
        guard
            let gym = preferences.venues.first(where: { $0.id == gymID }),
            let movement = args["movement"]?.stringValue.flatMap(TrainingCoverageGroup.init(rawValue:))
        else { return errorOutcome(tool: call.name, message: "Choose an existing gym and movement group.") }
        let results = gym.substitutions(
            movement: movement,
            exercise: args["exercise"]?.stringValue ?? "",
            excludingMachineID: args["unavailable_machine_id"]?.stringValue,
            library: preferences.exerciseLibrary ?? []
        )
        return gymResult(call, value: results, title: "Found equipment-matched substitutes")
    }
}
