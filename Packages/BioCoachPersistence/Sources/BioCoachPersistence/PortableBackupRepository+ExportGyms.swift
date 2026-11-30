import BioCoachDomain
import Foundation

extension PortableBackupRepository {
    func appendGymRecords(
        _ preferences: TrainingVenuePreferences,
        to records: inout [PortableBackup.Record],
        at timestamp: Date,
        includeExercisePhotos: Bool
    ) throws {
        for membership in preferences.memberships {
            try records.append(record(
                "membership:\(membership.id)",
                .gyms,
                revision: 0,
                updatedAt: timestamp,
                payload: membership
            ))
        }
        for venue in preferences.venues {
            try records.append(record(
                "venue:\(venue.id)",
                .gyms,
                revision: 0,
                updatedAt: timestamp,
                payload: portableVenue(venue)
            ))
            try appendMachineRecords(
                venue,
                to: &records,
                at: timestamp,
                includeExercisePhotos: includeExercisePhotos
            )
        }
        for exercise in preferences.exerciseLibrary ?? [] {
            try records.append(record(
                exercise.id,
                .exercises,
                revision: 0,
                updatedAt: timestamp,
                payload: exercise
            ))
        }
    }

    func appendMachineRecords(
        _ venue: TrainingVenueProfile,
        to records: inout [PortableBackup.Record],
        at timestamp: Date,
        includeExercisePhotos: Bool
    ) throws {
        for sourceMachine in venue.machines ?? [] {
            let machine = portableMachine(sourceMachine)
            try records.append(record(
                "\(venue.id):\(machine.id)",
                .equipment,
                revision: 0,
                updatedAt: timestamp,
                payload: PortableMachine(venueID: venue.id, machine: machine)
            ))
            guard includeExercisePhotos, let data = sourceMachine.photoData else { continue }
            let reference = PortableMachinePhotoReference(venueID: venue.id, machineID: machine.id)
            try records.append(record(
                "machine-photo:\(venue.id):\(machine.id)",
                .equipment,
                revision: 0,
                updatedAt: timestamp,
                payload: reference,
                photos: [.exercise: data]
            ))
        }
    }
}
