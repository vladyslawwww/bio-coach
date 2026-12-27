import Foundation

extension PlateCalculator {
    private static let milliScale = 1000.0
    private static let maxDPStates = 20000

    static func solvePerSide(neededKg: Double, sortedPlates: [Double]) -> [PlateCount] {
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
            let scaled = (plate * milliScale).rounded()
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
        if reducedTarget > maxDPStates {
            return greedySolve(neededKg: neededKg, sortedPlates: sortedPlates)
        }
        let reducedPlates = rawPlates.map { (kg: $0.kg, units: $0.mg / divisor) }
        return dynamicProgrammingSolve(targetUnits: reducedTarget, plateUnits: reducedPlates)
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
        let maxCount = Double(Int.max / 4)
        for plate in sortedPlates {
            let ratio = ((remaining + 1e-9) / plate).rounded(.down)
            guard ratio >= 1, ratio < maxCount else { continue }
            let qty = Int(ratio)
            let contribution = Double(qty) * plate
            guard contribution.isFinite, contribution <= remaining + 1e-9 else { continue }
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
