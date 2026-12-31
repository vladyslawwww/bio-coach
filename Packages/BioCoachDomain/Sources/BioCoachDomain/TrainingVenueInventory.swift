/// Gym inventory edits shared by the Train screens and Coach tools.
public extension TrainingVenuePreferences {
    /// Replaces the gym in place or appends a new one.
    mutating func upsertVenue(_ venue: TrainingVenueProfile) {
        if let index = venues.firstIndex(where: { $0.id == venue.id }) {
            venues[index] = venue
        } else {
            venues.append(venue)
        }
    }

    /// Returns false when the gym is unknown.
    mutating func removeVenue(id: String) -> Bool {
        guard let index = venues.firstIndex(where: { $0.id == id }) else { return false }
        venues.remove(at: index)
        if defaultVenueID == id {
            defaultVenueID = nil
        }
        return true
    }

    /// Replaces the machine in place or appends a new one. Returns false when the gym is unknown.
    mutating func upsertMachine(_ machine: GymMachineProfile, venueID: String) -> Bool {
        guard let venue = venues.firstIndex(where: { $0.id == venueID }) else { return false }
        var machines = venues[venue].machines ?? []
        if let index = machines.firstIndex(where: { $0.id == machine.id }) {
            machines[index] = machine
        } else {
            machines.append(machine)
        }
        venues[venue].machines = machines
        return true
    }

    /// Removes a machine and the swap choices that name it. Returns false when either ID is unknown.
    mutating func removeMachine(id: String, venueID: String) -> Bool {
        guard
            let venue = venues.firstIndex(where: { $0.id == venueID }),
            let index = venues[venue].machines?.firstIndex(where: { $0.id == id })
        else { return false }
        venues[venue].machines?.remove(at: index)
        venues[venue].swapPreferences?.removeAll {
            $0.originalMachineID == id || $0.replacementMachineID == id
        }
        return true
    }
}
