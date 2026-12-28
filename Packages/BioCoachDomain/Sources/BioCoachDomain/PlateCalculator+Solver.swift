import Foundation

extension PlateCalculator {
    private static let milliScale = 1000.0
    private static let maxDPStates = 100_000

    static func solvePerSide(targetKg: Double, barKg: Double, sortedPlates: [Double]) -> [PlateCount] {
        let neededKg = (targetKg - barKg) / 2
        guard !sortedPlates.isEmpty, neededKg.isFinite, neededKg > 0 else {
            return []
        }
        let maxMilligrams = Double(Int.max / 4)
        let scaledTarget = (neededKg * milliScale + 1e-6).rounded(.down)
        guard scaledTarget >= 1, scaledTarget < maxMilligrams else {
            return greedySolve(neededKg: neededKg, sortedPlates: sortedPlates)
        }
        let targetMg = Int(scaledTarget)
        let rawPlates = sortedPlates.compactMap { plate -> (kg: Double, mg: Int)? in
            let scaled = (plate * milliScale - 1e-8).rounded(.up)
            guard scaled >= 1, scaled < maxMilligrams else { return nil }
            let mg = Int(scaled)
            guard mg <= targetMg else { return nil }
            return (plate, mg)
        }
        guard !rawPlates.isEmpty else {
            return []
        }
        let divisor = rawPlates.reduce(rawPlates[0].mg) { gcd($0, $1.mg) }
        let reducedTarget = targetMg / divisor
        let reducedPlates = rawPlates.map { (kg: $0.kg, units: $0.mg / divisor) }
        let counts = reducedTarget <= maxDPStates
            ? dynamicProgrammingSolve(targetUnits: reducedTarget, plateUnits: reducedPlates)
            : boundedSparseSolve(
                targetUnits: reducedTarget,
                plateUnits: reducedPlates,
                maxStates: maxDPStates,
                neededKg: neededKg,
                sortedPlates: sortedPlates
            )
        // Rounded gram units can understate the physical weight of custom plates.
        let physicalKg = counts.reduce(0.0) { $0 + $1.weightKg * Double($1.countPerSide) }
        if barKg + 2 * physicalKg <= targetKg {
            return counts
        }
        return greedySolve(neededKg: neededKg, sortedPlates: sortedPlates)
    }

    private static func dynamicProgrammingSolve(
        targetUnits: Int,
        plateUnits: [(kg: Double, units: Int)]
    ) -> [PlateCount] {
        var minPlates = [Int32](repeating: Int32.max, count: targetUnits + 1)
        var chosenIndex = [Int32](repeating: -1, count: targetUnits + 1)
        minPlates[0] = 0
        for sum in 1 ... targetUnits {
            for (idx, plate) in plateUnits.enumerated() where plate.units <= sum {
                let prev = minPlates[sum - plate.units]
                if prev != Int32.max, prev + 1 < minPlates[sum] {
                    minPlates[sum] = prev + 1
                    chosenIndex[sum] = Int32(idx)
                }
            }
        }
        guard let bestSum = (0 ... targetUnits).reversed().first(where: { minPlates[$0] != Int32.max }) else {
            return []
        }
        var countsByIdx: [Int: Int] = [:]
        var cursor = bestSum
        while cursor > 0 {
            let idx = Int(chosenIndex[cursor])
            countsByIdx[idx, default: 0] += 1
            cursor -= plateUnits[idx].units
        }
        return countsByIdx.keys.sorted().map { idx in
            PlateCount(weightKg: plateUnits[idx].kg, countPerSide: countsByIdx[idx] ?? 0)
        }
    }

    static func greedySolve(neededKg: Double, sortedPlates: [Double]) -> [PlateCount] {
        var remaining = neededKg
        var counts: [PlateCount] = []
        let maxCount = Double(Int.max / 4)
        for plate in sortedPlates {
            let ratio = (remaining / plate).rounded(.down)
            guard ratio >= 1, ratio < maxCount else { continue }
            let qty = Int(ratio)
            let contribution = Double(qty) * plate
            guard contribution.isFinite, contribution <= remaining else { continue }
            counts.append(PlateCount(weightKg: plate, countPerSide: qty))
            remaining = max(0, remaining - contribution)
        }
        return counts
    }

    private static func gcd(_ lhs: Int, _ rhs: Int) -> Int {
        var first = abs(lhs)
        var second = abs(rhs)
        while second != 0 {
            let rem = first % second
            first = second
            second = rem
        }
        return max(1, first)
    }
}
