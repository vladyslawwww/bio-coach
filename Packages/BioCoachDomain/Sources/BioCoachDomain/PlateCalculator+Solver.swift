import Foundation

extension PlateCalculator {
    private static let unitScale = 20.0
    private static let maxDPUnits = 10000

    static func solvePerSide(neededKg: Double, sortedPlates: [Double]) -> [PlateCount] {
        guard !sortedPlates.isEmpty else {
            return []
        }
        let targetUnitsDouble = (neededKg * unitScale).rounded(.down)
        if targetUnitsDouble > Double(maxDPUnits) {
            return greedySolve(neededKg: neededKg, sortedPlates: sortedPlates)
        }
        let targetUnits = Int(targetUnitsDouble)
        let plateUnits = sortedPlates.compactMap { plate -> (kg: Double, units: Int)? in
            let scaled = (plate * unitScale).rounded()
            guard scaled >= 1, scaled <= Double(targetUnits) else { return nil }
            return (plate, Int(scaled))
        }
        guard !plateUnits.isEmpty else {
            return []
        }
        return dynamicProgrammingSolve(targetUnits: targetUnits, plateUnits: plateUnits)
    }

    private static func dynamicProgrammingSolve(
        targetUnits: Int,
        plateUnits: [(kg: Double, units: Int)]
    ) -> [PlateCount] {
        var minPlates = [Int](repeating: Int.max, count: targetUnits + 1)
        var chosenIndex = [Int](repeating: -1, count: targetUnits + 1)
        minPlates[0] = 0
        for sum in 1 ... targetUnits {
            for (idx, plate) in plateUnits.enumerated() where plate.units <= sum {
                let prev = minPlates[sum - plate.units]
                if prev != Int.max, prev + 1 < minPlates[sum] {
                    minPlates[sum] = prev + 1
                    chosenIndex[sum] = idx
                }
            }
        }
        guard let bestSum = (0 ... targetUnits).reversed().first(where: { minPlates[$0] != Int.max }) else {
            return []
        }
        var countsByIdx: [Int: Int] = [:]
        var cursor = bestSum
        while cursor > 0 {
            let idx = chosenIndex[cursor]
            countsByIdx[idx, default: 0] += 1
            cursor -= plateUnits[idx].units
        }
        return countsByIdx.keys.sorted().map { idx in
            PlateCount(weightKg: plateUnits[idx].kg, countPerSide: countsByIdx[idx] ?? 0)
        }
    }

    private static func greedySolve(neededKg: Double, sortedPlates: [Double]) -> [PlateCount] {
        var remaining = neededKg
        var counts: [PlateCount] = []
        for plate in sortedPlates {
            let ratio = ((remaining + 1e-6) / plate).rounded(.down)
            guard ratio >= 1, ratio < Double(Int.max) else { continue }
            let qty = Int(ratio)
            counts.append(PlateCount(weightKg: plate, countPerSide: qty))
            remaining -= Double(qty) * plate
        }
        return counts
    }
}
