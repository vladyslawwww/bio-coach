import Foundation

/// Single plate denomination and count per side of a barbell.
public struct PlateCount: Codable, Equatable, Sendable {
    public let weightKg: Double
    public let countPerSide: Int

    public init(weightKg: Double, countPerSide: Int) {
        self.weightKg = max(0, weightKg)
        self.countPerSide = max(0, countPerSide)
    }
}

/// Exact barbell plate loading breakdown for a target working load.
public struct PlateLoadout: Codable, Equatable, Sendable {
    public let targetLoadKg: Double
    public let achievableLoadKg: Double
    public let barWeightKg: Double
    public let platesPerSide: [PlateCount]
    public let remainderKg: Double

    public init(
        targetLoadKg: Double,
        achievableLoadKg: Double,
        barWeightKg: Double,
        platesPerSide: [PlateCount],
        remainderKg: Double
    ) {
        self.targetLoadKg = targetLoadKg
        self.achievableLoadKg = achievableLoadKg
        self.barWeightKg = barWeightKg
        self.platesPerSide = platesPerSide
        self.remainderKg = remainderKg
    }
}

/// Deterministic warm-up ramp set calculated from working load.
public struct WarmupSetTarget: Codable, Equatable, Sendable {
    public let loadKg: Double
    public let reps: Int
    public let percentOfWorkingLoad: Int

    public init(loadKg: Double, reps: Int, percentOfWorkingLoad: Int) {
        self.loadKg = max(0, loadKg)
        self.reps = max(1, reps)
        self.percentOfWorkingLoad = min(max(percentOfWorkingLoad, 1), 100)
    }
}

/// Pure barbell plate breakdown and warm-up ramp calculator.
public enum PlateCalculator {
    public static let standardBarKg: Double = 20.0
    public static let standardPlatesKg: [Double] = [25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25]

    /// Computes exact plates per side for a target barbell load.
    public static func calculate(
        targetLoadKg: Double,
        barWeightKg: Double = standardBarKg,
        availablePlatesKg: [Double] = standardPlatesKg
    ) -> PlateLoadout {
        let safeBar = barWeightKg.isFinite ? max(0, barWeightKg) : standardBarKg
        let safeTarget = targetLoadKg.isFinite ? max(0, targetLoadKg) : 0
        guard safeTarget > safeBar else {
            return PlateLoadout(
                targetLoadKg: safeTarget,
                achievableLoadKg: safeBar,
                barWeightKg: safeBar,
                platesPerSide: [],
                remainderKg: 0
            )
        }
        let sortedPlates = availablePlatesKg
            .filter { $0.isFinite && $0 > 0 }
            .sorted(by: >)
        var remainingPerSide = (safeTarget - safeBar) / 2.0
        var counts: [PlateCount] = []
        for plate in sortedPlates {
            let qty = Int((remainingPerSide + 1e-6) / plate)
            if qty > 0 {
                counts.append(PlateCount(weightKg: plate, countPerSide: qty))
                remainingPerSide -= Double(qty) * plate
            }
        }
        let loadedPerSide = counts.reduce(0.0) { $0 + ($1.weightKg * Double($1.countPerSide)) }
        let achievable = roundQuarter(safeBar + (loadedPerSide * 2.0))
        let remainder = roundQuarter(max(0, safeTarget - achievable))
        return PlateLoadout(
            targetLoadKg: safeTarget,
            achievableLoadKg: achievable,
            barWeightKg: safeBar,
            platesPerSide: counts,
            remainderKg: remainder
        )
    }

    /// Generates a low-fatigue 3-set warm-up ramp (50% x 6, 70% x 4, 85% x 2).
    public static func warmupRamp(
        workingLoadKg: Double,
        barWeightKg: Double = standardBarKg,
        availablePlatesKg: [Double] = standardPlatesKg
    ) -> [WarmupSetTarget] {
        let safeBar = barWeightKg.isFinite ? max(0, barWeightKg) : standardBarKg
        guard workingLoadKg.isFinite, workingLoadKg > safeBar else {
            return []
        }
        let steps: [(percent: Int, reps: Int)] = [(50, 6), (70, 4), (85, 2)]
        var results: [WarmupSetTarget] = []
        for step in steps {
            let raw = workingLoadKg * Double(step.percent) / 100.0
            let snapped = calculate(
                targetLoadKg: max(safeBar, raw),
                barWeightKg: safeBar,
                availablePlatesKg: availablePlatesKg
            ).achievableLoadKg
            if snapped < workingLoadKg, results.last?.loadKg != snapped {
                results.append(WarmupSetTarget(
                    loadKg: snapped,
                    reps: step.reps,
                    percentOfWorkingLoad: step.percent
                ))
            }
        }
        return results
    }

    private static func roundQuarter(_ value: Double) -> Double {
        (value * 4.0).rounded() / 4.0
    }
}
