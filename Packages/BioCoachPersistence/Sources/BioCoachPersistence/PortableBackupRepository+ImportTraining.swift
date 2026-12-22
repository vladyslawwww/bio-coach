import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func importGym(_ record: PortableBackup.Record) async throws {
        var snapshot = try await trainingPlan.load() ?? emptyTrainingPlan()
        var preferences = snapshot.venuePreferences ?? TrainingVenuePreferences()
        if record.id.hasPrefix("membership:") {
            let membership = try decode(record, as: GymMembershipProfile.self)
            guard record.id == "membership:\(membership.id)" else { throw PortableBackupError.invalidRecord }
            preferences.memberships.removeAll { $0.id == membership.id }
            preferences.memberships.append(membership)
        } else if record.id.hasPrefix("venue:") {
            let decodedVenue = try decode(record, as: TrainingVenueProfile.self)
            guard record.id == "venue:\(decodedVenue.id)" else { throw PortableBackupError.invalidRecord }
            let venue = TrainingVenueProfile(
                id: decodedVenue.id,
                name: decodedVenue.name,
                equipment: decodedVenue.equipment,
                equipmentCategory: decodedVenue.equipmentCategory,
                swapPreferences: decodedVenue.swapPreferences ?? []
            )
            preferences.venues.removeAll { $0.id == venue.id }
            preferences.venues.append(venue)
        }
        snapshot = copy(snapshot, venuePreferences: preferences)
        try await trainingPlan.save(snapshot)
    }

    func importMachine(_ record: PortableBackup.Record) async throws {
        let incoming = try decode(record, as: PortableMachine.self)
        guard record.id == "\(incoming.venueID):\(incoming.machine.id)" else {
            throw PortableBackupError.invalidRecord
        }
        let machine = portableMachine(incoming.machine)
        let snapshot = try await trainingPlan.load() ?? emptyTrainingPlan()
        var preferences = snapshot.venuePreferences ?? TrainingVenuePreferences()
        guard let venueIndex = preferences.venues.firstIndex(where: { $0.id == incoming.venueID })
        else { throw PortableBackupError.invalidRecord }
        var venue = preferences.venues[venueIndex]
        var machines = venue.machines ?? []
        machines.removeAll { $0.id == machine.id }
        machines.append(machine)
        venue.machines = machines
        preferences.venues[venueIndex] = venue
        try await trainingPlan.save(copy(snapshot, venuePreferences: preferences))
    }

    func importMachinePhoto(_ record: PortableBackup.Record) async throws {
        guard let data = record.photos[.exercise] else { return }
        let reference = try decode(record, as: PortableMachinePhotoReference.self)
        guard record.id == "machine-photo:\(reference.venueID):\(reference.machineID)" else {
            throw PortableBackupError.invalidRecord
        }
        let snapshot = try await trainingPlan.load() ?? emptyTrainingPlan()
        var preferences = snapshot.venuePreferences ?? TrainingVenuePreferences()
        guard let venueIndex = preferences.venues.firstIndex(where: { $0.id == reference.venueID })
        else { throw PortableBackupError.invalidRecord }
        var venue = preferences.venues[venueIndex]
        var machines = venue.machines ?? []
        guard let machineIndex = machines.firstIndex(where: { $0.id == reference.machineID }) else {
            throw PortableBackupError.invalidRecord
        }
        let machine = machines[machineIndex]
        machines[machineIndex] = GymMachineProfile(
            id: machine.id,
            name: machine.name,
            description: machine.description,
            exerciseName: machine.exerciseName,
            exerciseID: machine.exerciseID,
            movementGroup: machine.movementGroup,
            photoData: data
        )
        venue.machines = machines
        preferences.venues[venueIndex] = venue
        try await trainingPlan.save(copy(snapshot, venuePreferences: preferences))
    }

    func importExercise(_ record: PortableBackup.Record) async throws {
        let incoming = try decode(record, as: TrainingExerciseDefinition.self)
        guard record.id == incoming.id else { throw PortableBackupError.invalidRecord }
        let snapshot = try await trainingPlan.load() ?? emptyTrainingPlan()
        var preferences = snapshot.venuePreferences ?? TrainingVenuePreferences()
        var exercises = preferences.exerciseLibrary ?? []
        exercises.removeAll { $0.id == incoming.id }
        exercises.append(incoming)
        preferences.exerciseLibrary = exercises
        try await trainingPlan.save(copy(snapshot, venuePreferences: preferences))
    }
}
