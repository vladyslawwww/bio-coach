import BioCoachDomain
import Testing

@Suite("Gym inventory edits")
struct TrainingVenueInventoryTests {
    private func machine(_ id: String, name: String = "Press") -> GymMachineProfile {
        GymMachineProfile(id: id, name: name, exerciseName: "Chest Press", movementGroup: .push)
    }

    private func preferences() -> TrainingVenuePreferences {
        var result = TrainingVenuePreferences()
        result.upsertVenue(TrainingVenueProfile(
            id: "a",
            name: "Gym A",
            machines: [machine("one"), machine("two")],
            swapPreferences: [
                GymMachineSwapPreference(
                    exerciseID: "x", originalMachineID: "one", replacementMachineID: "two"
                ),
                GymMachineSwapPreference(
                    exerciseID: "x", originalMachineID: "two", replacementMachineID: "one"
                ),
                GymMachineSwapPreference(
                    exerciseID: "x", originalMachineID: "two", replacementMachineID: "three"
                ),
            ]
        ))
        result.upsertVenue(TrainingVenueProfile(id: "b", name: "Gym B"))
        result.defaultVenueID = "a"
        return result
    }

    @Test("Editing keeps gym and machine order")
    func editsStayInPlace() {
        var edited = preferences()
        var gym = edited.venues[0]
        gym.name = "Renamed"
        edited.upsertVenue(gym)
        #expect(edited.venues.map(\.name) == ["Renamed", "Gym B"])

        let changed1 = edited.upsertMachine(machine("one", name: "New press"), venueID: "a")
        #expect(changed1)
        let changed2 = edited.upsertMachine(machine("three"), venueID: "a")
        #expect(changed2)
        #expect(edited.venues[0].machines?.map(\.id) == ["one", "two", "three"])
        #expect(edited.venues[0].machines?.first?.name == "New press")
        let changed3 = edited.upsertMachine(machine("four"), venueID: "b")
        #expect(changed3)
        #expect(edited.venues[1].machines?.map(\.id) == ["four"])
    }

    @Test("Removing a machine also removes the swaps that name it")
    func removesMachineAndSwaps() {
        var edited = preferences()
        let changed4 = edited.removeMachine(id: "one", venueID: "a")
        #expect(changed4)
        #expect(edited.venues[0].machines?.map(\.id) == ["two"])
        #expect(edited.venues[0].swapPreferences?.map(\.replacementMachineID) == ["three"])
    }

    @Test("Removing the current gym clears the selection, and another gym leaves it alone")
    func removesGym() {
        var other = preferences()
        let changed5 = other.removeVenue(id: "b")
        #expect(changed5)
        #expect(other.defaultVenueID == "a")
        var current = preferences()
        let changed6 = current.removeVenue(id: "a")
        #expect(changed6)
        #expect(current.defaultVenueID == nil)
        #expect(current.venues.map(\.id) == ["b"])
    }

    @Test("Unknown identifiers change nothing")
    func unknownIdentifiers() {
        var edited = preferences()
        let removedGym = edited.removeVenue(id: "missing")
        let removedMachine = edited.removeMachine(id: "missing", venueID: "a")
        let removedElsewhere = edited.removeMachine(id: "one", venueID: "b")
        let added = edited.upsertMachine(machine("new"), venueID: "missing")
        #expect([removedGym, removedMachine, removedElsewhere, added] == [false, false, false, false])
        #expect(edited == preferences())
    }

    @Test("A machine keeps its exercise identity only for the same exercise")
    func exerciseIdentity() {
        let press = GymMachineProfile(
            id: "one", name: "M1", exerciseName: "Chest Press", exerciseID: "custom", movementGroup: .push
        )
        #expect(press.exerciseID(whenNamed: " chest press ") == "custom")
        #expect(press.exerciseID(whenNamed: "Shoulder Press") == nil)
    }
}
