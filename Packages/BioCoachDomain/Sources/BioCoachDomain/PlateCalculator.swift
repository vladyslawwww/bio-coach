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

/// Pure barbell plate breakdown and warm-up ramp calculator (exact to 1 g / 0.001 kg).
public enum PlateCalculator {
    public static let standardBarKg: Double = 20.0
    public static let standardPlatesKg: [Double] = [25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25]
    public static let maxSupportedLoadKg: Double = 10000.0

    /// Computes closest-achievable per-side plates without exceeding `targetLoadKg`.
    public static func calculate(
        targetLoadKg: Double,
        barWeightKg: Double = standardBarKg,
        availablePlatesKg: [Double] = standardPlatesKg
    ) -> PlateLoadout {
        let safeBar = barWeightKg.isFinite ? min(max(0, barWeightKg), maxSupportedLoadKg) : standardBarKg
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
        let cappedTarget = min(safeTarget, maxSupportedLoadKg)
        let sortedPlates = Array(Set(availablePlatesKg.filter { $0.isFinite && $0 > 0 })).sorted(by: >)
        let neededPerSide = (cappedTarget - safeBar) / 2.0
        let counts = solvePerSide(neededKg: neededPerSide, sortedPlates: sortedPlates)
        let loadedPerSide = counts.reduce(0.0) { $0 + ($1.weightKg * Double($1.countPerSide)) }
        let rawAchievable = safeBar + (loadedPerSide * 2.0)
        let achievable = rawAchievable.isFinite ? min(rawAchievable, safeTarget) : safeBar
        let remainder = max(0, safeTarget - achievable)
        return PlateLoadout(
            targetLoadKg: safeTarget,
            achievableLoadKg: achievable,
            barWeightKg: safeBar,
            platesPerSide: counts,
            remainderKg: remainder < 1e-9 ? 0 : remainder
        )
    }

    /// Generates a low-fatigue 3-set warm-up ramp (50% x 6, 70% x 4, 85% x 2).
    public static func warmupRamp(
        workingLoadKg: Double,
        barWeightKg: Double = standardBarKg,
        availablePlatesKg: [Double] = standardPlatesKg
    ) -> [WarmupSetTarget] {
        let safeBar = barWeightKg.isFinite ? min(max(0, barWeightKg), maxSupportedLoadKg) : standardBarKg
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
}
