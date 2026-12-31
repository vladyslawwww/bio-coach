import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func saveGymMachine(
        _ args: [String: BYOKJSONValue],
        in prefs: inout TrainingVenuePreferences
    ) -> String? {
        guard
            let venue = prefs.venues.firstIndex(where: { $0.id == args["gym_id"]?.stringValue }),
            let name = gymText(args["name"]), let exercise = gymText(args["exercise"]),
            let movement = args["movement"]?.stringValue.flatMap(TrainingCoverageGroup.init(rawValue:)),
            let metrics = machineMetrics(args)
        else { return nil }
        let id = args["id"]?.stringValue ?? TrainingExerciseIdentity.id(for: name)
        guard !id.isEmpty, id.count <= 120 else { return nil }
        var machines = prefs.venues[venue].machines ?? []
        let existing = machines.first { $0.id == id }
        let machine = GymMachineProfile(
            id: id,
            name: name,
            description: args["description"]?.stringValue ?? existing?.description ?? "",
            exerciseName: exercise,
            exerciseID: gymText(args["exercise_id"]) ??
                (existing?.exerciseName == exercise ? existing?.exerciseID : nil),
            movementGroup: movement,
            photoData: existing?.photoData,
            settings: metrics.settings ?? existing?.settings,
            loadIncrementKg: metrics.increment ?? existing?.loadIncrementKg,
            cableRatio: metrics.ratio ?? existing?.cableRatio
        )
        machines.removeAll { $0.id == id }
        machines.append(machine)
        prefs.venues[venue].machines = machines
        return id
    }

    private struct MachineMetrics {
        let settings: [String: String]?
        let increment: Double?
        let ratio: Double?
    }

    private func machineMetrics(_ args: [String: BYOKJSONValue]) -> MachineMetrics? {
        let increment = args["load_increment_kg"]?.doubleValue
        let ratio = args["cable_ratio"]?.doubleValue
        guard
            args["load_increment_kg"] == nil || increment.map({ $0.isFinite && $0 > 0 }) == true,
            args["cable_ratio"] == nil || ratio.map({ $0.isFinite && $0 > 0 }) == true
        else { return nil }
        guard let input = args["settings"] else { return MachineMetrics(
            settings: nil,
            increment: increment,
            ratio: ratio
        ) }
        guard let pairs = input.objectValue, pairs.count <= 30 else { return nil }
        let settings = pairs.compactMapValues(gymText)
        guard
            settings.count == pairs.count,
            settings.keys.allSatisfy({ (1 ... 100).contains($0.count) })
        else {
            return nil
        }
        return MachineMetrics(settings: settings, increment: increment, ratio: ratio)
    }
}
