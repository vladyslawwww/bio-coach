import Foundation
import SpindleDomain

/// Food counts protein, calories and water, each only when the person tracks it.
extension PillarCalendarEngine {
    static func foodParts(
        day: Date, dayID: String, index: PillarCalendarDataIndex, thresholds: PillarGoalThresholds
    ) -> [PillarPart] {
        if index.isFoodUnknown(on: day, dayID: dayID) {
            return []
        }
        let nutrition = index.snapshotsByDayID[dayID]?.nutrition
        var parts: [PillarPart] = []
        if index.isTracked(index.proteinDays, on: day) {
            let grams = nutrition?.proteinGrams ?? 0
            let target = nutrition?.targetProteinGrams ?? 0
            parts.append(PillarPart(
                title: "Protein",
                reading: target > 0
                    ? "\(safeRoundedInt(grams)) of \(safeRoundedInt(target)) g protein" : "No food logged",
                progress: target > 0 ? grams / target / thresholds.proteinTargetRatio : 0,
                next: .eat
            ))
        }
        if index.isTracked(index.calorieDays, on: day) {
            let eaten = Double(nutrition?.caloriesKcal ?? 0)
            let target = Double(nutrition?.targetCaloriesKcal ?? 0)
            parts.append(PillarPart(
                title: "Calories",
                reading: target > 0
                    ? "\(Int(eaten).formatted()) of \(Int(target).formatted()) kcal" : "No food logged",
                progress: calorieProgress(eaten: eaten, target: target),
                next: target > 0 && eaten > target ? nil : .eat
            ))
        }
        if index.isTracked(index.waterDays, on: day) {
            let logged = index.waterMlByDayID[dayID, default: 0]
            parts.append(PillarPart(
                title: "Water",
                reading: "\(logged.formatted()) of \(index.waterGoalMl.formatted()) mL water",
                progress: index.hydrationRatio(for: dayID) / thresholds.hydrationTargetRatio,
                next: .drink
            ))
        }
        return parts
    }

    /// Full within a tenth of the target on either side, because no day lands on the exact number.
    static func calorieProgress(eaten: Double, target: Double) -> Double {
        guard target > 0, eaten > 0 else { return 0 }
        let ratio = eaten / target
        return ratio > 1.1 ? 1.1 / ratio : ratio / 0.9
    }

    private static func safeRoundedInt(_ value: Double) -> Int {
        guard value.isFinite else { return 0 }
        return Int(min(max(value, 0), 100_000).rounded())
    }
}
