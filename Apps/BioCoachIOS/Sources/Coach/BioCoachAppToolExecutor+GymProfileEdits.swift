import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func saveGym(
        _ args: [String: BYOKJSONValue],
        in prefs: inout TrainingVenuePreferences
    ) -> String? {
        guard let name = gymText(args["name"]), let equipment = gymList(args["equipment"]) else { return nil }
        let id = args["id"]?.stringValue ?? TrainingExerciseIdentity.id(for: name)
        guard !id.isEmpty, id.count <= 120 else { return nil }
        let plate = args["smallest_plate_kg"]?.doubleValue
        guard args["smallest_plate_kg"] == nil || plate.map({ $0.isFinite && $0 > 0 }) == true
        else { return nil }
        let index = prefs.venues.firstIndex { $0.id == id }
        var gym = index.map { prefs.venues[$0] } ?? TrainingVenueProfile(id: id, name: name)
        gym.name = name
        if args["equipment"] != nil {
            gym.equipment = equipment
        }
        if let plate {
            gym.smallestPlateKg = plate
        }
        if let index {
            prefs.venues[index] = gym
        } else {
            prefs.venues.append(gym)
        }
        if args["make_default"]?.boolValue == true {
            prefs.defaultVenueID = id
        }
        if args["make_default"]?.boolValue == false, prefs.defaultVenueID == id {
            prefs.defaultVenueID = nil
        }
        return id
    }

    func deleteGymRecord(
        _ args: [String: BYOKJSONValue], in prefs: inout TrainingVenuePreferences
    ) -> String? {
        guard let id = gymText(args["id"]) else { return nil }
        switch args["kind"]?.stringValue {
        case "gym":
            guard prefs.venues.contains(where: { $0.id == id }) else { return nil }
            prefs.venues.removeAll { $0.id == id }
            if prefs.defaultVenueID == id {
                prefs.defaultVenueID = nil
            }
        case "machine":
            guard
                let index = prefs.venues.firstIndex(where: { $0.id == args["gym_id"]?.stringValue }),
                prefs.venues[index].machines?.contains(where: { $0.id == id }) == true
            else { return nil }
            prefs.venues[index].machines?.removeAll { $0.id == id }
            prefs.venues[index].swapPreferences?.removeAll {
                $0.originalMachineID == id || $0.replacementMachineID == id
            }
        case "exercise":
            guard prefs.exerciseLibrary?.contains(where: { $0.id == id }) == true else { return nil }
            prefs.exerciseLibrary?.removeAll { $0.id == id }
        default: return nil
        }
        return id
    }
}
