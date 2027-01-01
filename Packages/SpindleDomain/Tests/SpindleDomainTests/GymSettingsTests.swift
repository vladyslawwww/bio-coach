import SpindleDomain
import Testing

@Suite("Gym settings")
struct GymSettingsTests {
    private func machine(_ id: String, name: String = "Press") -> GymMachineProfile {
        GymMachineProfile(id: id, name: name, exerciseName: "Chest Press", movementGroup: .push)
    }

    private func settings() -> GymSettings {
        var result = GymSettings()
        result.upsertVenue(TrainingVenueProfile(
            id: "a",
            name: "Gym A",
            machines: [machine("one"), machine("two")]
        ))
        result.upsertVenue(TrainingVenueProfile(id: "b", name: "Gym B"))
        result.defaultVenueID = "a"
        return result
    }

    @Test("Editing keeps gym and machine order")
    func editsStayInPlace() {
        var edited = settings()
        var gym = edited.venues[0]
        gym.name = "Renamed"
        edited.upsertVenue(gym)
        #expect(edited.venues.map(\.name) == ["Renamed", "Gym B"])

        let changed1 = edited.upsertMachine(machine("one", name: "New press"), venueID: "a")
        #expect(changed1)
        let changed2 = edited.upsertMachine(machine("three"), venueID: "a")
        #expect(changed2)
        #expect(edited.venues[0].machines.map(\.id) == ["one", "two", "three"])
        #expect(edited.venues[0].machines.first?.name == "New press")
        let changed3 = edited.upsertMachine(machine("four"), venueID: "b")
        #expect(changed3)
        #expect(edited.venues[1].machines.map(\.id) == ["four"])
    }

    @Test("Removing a machine leaves the others")
    func removesMachine() {
        var edited = settings()
        let changed4 = edited.removeMachine(id: "one", venueID: "a")
        #expect(changed4)
        #expect(edited.venues[0].machines.map(\.id) == ["two"])
    }

    @Test("Removing the current gym clears the selection, and another gym leaves it alone")
    func removesGym() {
        var other = settings()
        let changed5 = other.removeVenue(id: "b")
        #expect(changed5)
        #expect(other.defaultVenueID == "a")
        var current = settings()
        let changed6 = current.removeVenue(id: "a")
        #expect(changed6)
        #expect(current.defaultVenueID == nil)
        #expect(current.venues.map(\.id) == ["b"])
    }

    @Test("Unknown identifiers change nothing")
    func unknownIdentifiers() {
        var edited = settings()
        let removedGym = edited.removeVenue(id: "missing")
        let removedMachine = edited.removeMachine(id: "missing", venueID: "a")
        let removedElsewhere = edited.removeMachine(id: "one", venueID: "b")
        let added = edited.upsertMachine(machine("new"), venueID: "missing")
        #expect([removedGym, removedMachine, removedElsewhere, added] == [false, false, false, false])
        #expect(edited == settings())
    }

    @Test("A machine keeps its exercise identity only for the same exercise")
    func exerciseIdentity() {
        let press = GymMachineProfile(
            id: "one", name: "M1", exerciseName: "Chest Press", exerciseID: "custom", movementGroup: .push
        )
        #expect(press.exerciseID(whenNamed: " chest press ") == "custom")
        #expect(press.exerciseID(whenNamed: "Shoulder Press") == nil)
    }

    @Test("A fee that is not a real cost counts as no fee", arguments: [-20, Double.nan, .infinity])
    func invalidFee(_ fee: Double) {
        var settings = GymSettings(monthlyFee: 45)
        settings.setMonthlyFee(fee)
        #expect(settings.monthlyFee == 0)
        #expect(GymSettings(monthlyFee: fee).monthlyFee == 0)
        settings.setMonthlyFee(30)
        #expect(settings.monthlyFee == 30)
    }
}
