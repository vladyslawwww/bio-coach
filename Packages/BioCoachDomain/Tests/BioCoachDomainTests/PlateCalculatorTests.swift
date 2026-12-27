import BioCoachDomain
import Testing

@Suite("Barbell plate calculator and warm-up ramps")
struct PlateCalculatorTests {
    @Test("FAC-5: Calculates exact per-side plates for standard 20 kg barbell")
    func exactPlateBreakdown() {
        let loadout = PlateCalculator.calculate(targetLoadKg: 102.5)
        #expect(loadout.achievableLoadKg == 102.5)
        #expect(loadout.remainderKg == 0)
        #expect(loadout.platesPerSide == [
            PlateCount(weightKg: 25.0, countPerSide: 1),
            PlateCount(weightKg: 15.0, countPerSide: 1),
            PlateCount(weightKg: 1.25, countPerSide: 1),
        ])
    }

    @Test("FAC-5: Returns empty plates at or below bar weight and reports non-zero remainder")
    func barWeightFloorAndRemainder() {
        let barOnly = PlateCalculator.calculate(targetLoadKg: 20.0)
        #expect(barOnly.platesPerSide.isEmpty)
        #expect(barOnly.achievableLoadKg == 20.0)
        #expect(barOnly.remainderKg == 0)

        let unachievable = PlateCalculator.calculate(
            targetLoadKg: 61.0,
            availablePlatesKg: [20.0, 10.0, 5.0, 2.5, 0.0, -5.0]
        )
        #expect(unachievable.achievableLoadKg == 60.0)
        #expect(unachievable.remainderKg == 1.0)

        // Custom non-canonical denominations [4, 3] reach 32 kg exactly via two 3 kg plates per side.
        let custom = PlateCalculator.calculate(
            targetLoadKg: 32.0,
            barWeightKg: 20.0,
            availablePlatesKg: [4.0, 3.0]
        )
        #expect(custom.achievableLoadKg == 32.0)
        #expect(custom.remainderKg == 0)
        #expect(custom.platesPerSide == [PlateCount(weightKg: 3.0, countPerSide: 2)])

        // Huge target values stay safe from integer overflow.
        let huge = PlateCalculator.calculate(targetLoadKg: 1e30, barWeightKg: 20.0)
        #expect(huge.achievableLoadKg >= 20.0)
    }

    @Test("FAC-5: Warm-up ramp produces ascending low-fatigue sets below working load")
    func warmupRampProgression() {
        let ramp = PlateCalculator.warmupRamp(workingLoadKg: 100.0)
        #expect(ramp.count == 3)
        #expect(ramp[0] == WarmupSetTarget(loadKg: 50.0, reps: 6, percentOfWorkingLoad: 50))
        #expect(ramp[1] == WarmupSetTarget(loadKg: 70.0, reps: 4, percentOfWorkingLoad: 70))
        #expect(ramp[2] == WarmupSetTarget(loadKg: 85.0, reps: 2, percentOfWorkingLoad: 85))

        #expect(PlateCalculator.warmupRamp(workingLoadKg: 20.0).isEmpty)
        let lightRamp = PlateCalculator.warmupRamp(workingLoadKg: 30.0)
        #expect(lightRamp.first?.loadKg == 20.0)
    }
}
