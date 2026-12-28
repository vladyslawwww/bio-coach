import Foundation

extension PlateCalculator {
    private struct SparseState {
        let count: Int
        let prev: Int
        let idx: Int
    }

    private struct SparseSearch {
        let targetUnits: Int
        let plateUnits: [(kg: Double, units: Int)]
        let maxStates: Int
        var states: [Int: SparseState] = [0: SparseState(count: 0, prev: -1, idx: -1)]
        var frontier = [0]
        var bestSum = 0

        mutating func run() -> [PlateCount] {
            var head = 0
            while head < frontier.count {
                let sum = frontier[head]
                head += 1
                if let entry = states[sum] {
                    expand(sum: sum, entry: entry)
                }
            }
            return reconstruct()
        }

        private mutating func expand(sum: Int, entry: SparseState) {
            for (idx, plate) in plateUnits.enumerated() {
                let nextSum = sum + plate.units
                guard nextSum <= targetUnits else { continue }
                let nextCount = entry.count + 1
                if let existing = states[nextSum] {
                    if nextCount < existing.count {
                        states[nextSum] = SparseState(count: nextCount, prev: sum, idx: idx)
                    }
                    continue
                }
                guard states.count < maxStates else { continue }
                states[nextSum] = SparseState(count: nextCount, prev: sum, idx: idx)
                frontier.append(nextSum)
                if nextSum > bestSum {
                    bestSum = nextSum
                }
            }
        }

        private func reconstruct() -> [PlateCount] {
            var countsByIdx: [Int: Int] = [:]
            var cursor = bestSum
            while cursor > 0, let entry = states[cursor], entry.idx >= 0 {
                countsByIdx[entry.idx, default: 0] += 1
                cursor = entry.prev
            }
            return countsByIdx.keys.sorted().map { idx in
                PlateCount(weightKg: plateUnits[idx].kg, countPerSide: countsByIdx[idx] ?? 0)
            }
        }
    }

    static func boundedSparseSolve(
        targetUnits: Int,
        plateUnits: [(kg: Double, units: Int)],
        maxStates: Int,
        neededKg: Double,
        sortedPlates: [Double]
    ) -> [PlateCount] {
        var search = SparseSearch(
            targetUnits: targetUnits,
            plateUnits: plateUnits,
            maxStates: maxStates
        )
        let sparse = search.run()
        let greedy = greedySolve(neededKg: neededKg, sortedPlates: sortedPlates)
        let sparseKg = sparse.reduce(0.0) { $0 + $1.weightKg * Double($1.countPerSide) }
        let greedyKg = greedy.reduce(0.0) { $0 + $1.weightKg * Double($1.countPerSide) }
        return greedyKg > sparseKg + 1e-9 ? greedy : sparse
    }
}
