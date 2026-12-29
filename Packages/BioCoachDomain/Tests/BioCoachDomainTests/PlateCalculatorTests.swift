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

        // Exact single-plate per side (25 kg == targetMg) must select one 25 kg plate, not 20 + 5.
        let singlePlate = PlateCalculator.calculate(targetLoadKg: 70.0)
        #expect(singlePlate.platesPerSide == [PlateCount(weightKg: 25.0, countPerSide: 1)])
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

        // Custom non-canonical denominations [4, 3] reach 32 kg and 1022 kg exactly.
        let custom = PlateCalculator.calculate(
            targetLoadKg: 32.0,
            barWeightKg: 20.0,
            availablePlatesKg: [4.0, 3.0]
        )
        #expect(custom.achievableLoadKg == 32.0)
        #expect(custom.remainderKg == 0)
        #expect(custom.platesPerSide == [PlateCount(weightKg: 3.0, countPerSide: 2)])

        let largeExact = PlateCalculator.calculate(
            targetLoadKg: 1022.0,
            barWeightKg: 20.0,
            availablePlatesKg: [4.0, 3.0]
        )
        #expect(largeExact.achievableLoadKg == 1022.0)
        #expect(largeExact.remainderKg == 0)

        // Plates must never exceed target, and small remainders must stay preserved.
        let oversized = PlateCalculator.calculate(
            targetLoadKg: 22.5,
            barWeightKg: 20.0,
            availablePlatesKg: [1.274]
        )
        #expect(oversized.achievableLoadKg == 20.0)
        #expect(oversized.remainderKg == 2.5)

        let tinyRem = PlateCalculator.calculate(
            targetLoadKg: 22.504,
            barWeightKg: 20.0,
            availablePlatesKg: [1.25]
        )
        #expect(tinyRem.achievableLoadKg == 22.5)
        #expect(tinyRem.remainderKg > 0.003)

        // Huge finite target stays finite and bounded.
        let huge = PlateCalculator.calculate(targetLoadKg: 1e30, barWeightKg: 20.0)
        #expect(huge.achievableLoadKg.isFinite)
        #expect(huge.achievableLoadKg <= PlateCalculator.maxSupportedLoadKg)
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

    @Test("FAC-5: Rounded custom plates cannot exceed the requested physical load")
    func fractionalGramPlate() {
        let result = PlateCalculator.calculate(targetLoadKg: 22, availablePlatesKg: [1.0004, 0.5])
        #expect(result.platesPerSide == [PlateCount(weightKg: 0.5, countPerSide: 2)])
        #expect(result.achievableLoadKg == 22)
    }

    @Test func exactLoadWithCoprimePlateWeights() {
        let result = PlateCalculator.calculate(targetLoadKg: 62, availablePlatesKg: [4.001, 3])
        #expect(result.platesPerSide == [PlateCount(weightKg: 3, countPerSide: 7)])
        #expect(result.achievableLoadKg == 62)
    }

    @Test func decimalLoadFitsAtTheExactBarBudget() {
        let result = PlateCalculator.calculate(targetLoadKg: 21.4, availablePlatesKg: [0.5, 0.2])
        #expect(result.achievableLoadKg == 21.4)
        #expect(result.platesPerSide == [
            PlateCount(weightKg: 0.5, countPerSide: 1),
            PlateCount(weightKg: 0.2, countPerSide: 1),
        ])
    }

    @Test func heavierCustomPlateDoesNotHideAnExactSolution() {
        let result = PlateCalculator.calculate(targetLoadKg: 22, availablePlatesKg: [1.0004, 0.6, 0.5])
        #expect(result.achievableLoadKg == 22)
        #expect(result.platesPerSide == [PlateCount(weightKg: 0.5, countPerSide: 2)])
    }

    @Test("FAC-5: Exact fractional plates fill the remaining load when gram rounding would overload")
    func exactFallbackContribution() {
        // The larger plate rounds to 1 kg in the solver but physically exceeds the per-side budget.
        let result = PlateCalculator.calculate(targetLoadKg: 22, availablePlatesKg: [1.000000000001, 0.5])
        #expect(result.platesPerSide == [PlateCount(weightKg: 0.5, countPerSide: 2)])
        #expect(result.achievableLoadKg == 22)
        #expect(result.remainderKg == 0)
    }

    @Test func sparseSolverPreservesExactLoadAboveDenseDPCap() {
        let result = PlateCalculator.calculate(targetLoadKg: 222.054, availablePlatesKg: [10, 9.003])
        #expect(abs(result.achievableLoadKg - 222.054) < 1e-6)
        #expect(result.platesPerSide == [
            PlateCount(weightKg: 10, countPerSide: 2),
            PlateCount(weightKg: 9.003, countPerSide: 9),
        ])
    }

    @Test func tieBreaksEqualPlateCountTowardHeavierPlate() {
        let result = PlateCalculator.calculate(
            targetLoadKg: 64,
            availablePlatesKg: [10, 9, 8, 6, 5]
        )
        #expect(result.platesPerSide == [
            PlateCount(weightKg: 10, countPerSide: 1),
            PlateCount(weightKg: 6, countPerSide: 2),
        ])
    }

    @Test func sparseSolverPrefersFewerPlatesAtEqualLoad() {
        let result = PlateCalculator.calculate(targetLoadKg: 262.054, availablePlatesKg: [30, 10, 9.003])
        #expect(abs(result.achievableLoadKg - 262.054) < 1e-6)
        #expect(result.platesPerSide == [
            PlateCount(weightKg: 30, countPerSide: 1),
            PlateCount(weightKg: 10, countPerSide: 1),
            PlateCount(weightKg: 9.003, countPerSide: 9),
        ])
    }

    @Test func ignoresZeroAndNegativePlatesAndTrimsAttachmentCaption() {
        let result = PlateCalculator.calculate(targetLoadKg: 60, availablePlatesKg: [0, -5, 20])
        #expect(result.platesPerSide == [PlateCount(weightKg: 20, countPerSide: 1)])
        #expect(CoachChatAttachment(base64Data: "AA", caption: "   ").caption == nil)
        #expect(CoachChatAttachment(base64Data: "AA", caption: " Form ").caption == "Form")
    }
}
