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
        var gym = prefs.venues.first { $0.id == id } ?? TrainingVenueProfile(id: id, name: name)
        gym.name = name
        if args["equipment"] != nil {
            gym.equipment = equipment
        }
        if let plate {
            gym.smallestPlateKg = plate
        }
        prefs.upsertVenue(gym)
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
            guard prefs.removeVenue(id: id) else { return nil }
        case "machine":
            guard
                let gymID = args["gym_id"]?.stringValue,
                prefs.removeMachine(id: id, venueID: gymID) else { return nil }
        case "exercise":
            guard prefs.exerciseLibrary?.contains(where: { $0.id == id }) == true else { return nil }
            prefs.exerciseLibrary?.removeAll { $0.id == id }
        default: return nil
        }
        return id
    }
}
