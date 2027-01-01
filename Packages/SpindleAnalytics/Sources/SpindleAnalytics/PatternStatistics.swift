import Foundation

enum PatternStatistics {
    struct Link {
        let correlation: Double
        let chance: Double
    }

    /// The value that parts the days most evenly into "over it" and the rest.
    ///
    /// Usually the median. When many days share the highest value, such as 5 of 5, it is the next lower one.
    static func evenSplit(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        let median = sorted.count
            .isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
        let lower = sorted.last { $0 < median } ?? median
        func unevenness(_ split: Double) -> Int {
            abs(sorted.count - 2 * sorted.count { $0 > split })
        }
        return unevenness(lower) < unevenness(median) ? lower : median
    }

    /// Rank correlation after taking out weekends and slow trends, which move many things at once.
    ///
    /// Neighbouring days resemble each other, so they count as fewer independent days (Bartlett's formula).
    static func link(_ first: [Double], _ second: [Double], days: [Int], isWeekend: [Bool]) -> Link? {
        let shared = basis(days: days, isWeekend: isWeekend)
        guard
            let one = standardized(removing(shared, from: ranks(first))),
            let two = standardized(removing(shared, from: ranks(second)))
        else { return nil }
        let correlation = min(max(dot(one, two), -0.999), 0.999)
        let independent = Double(days.count) / sharedMemory(one, two, days: days)
        let freedom = independent - 3 - Double(shared.count)
        guard freedom > 1 else { return nil }
        // Fisher's transformation makes the correlation follow a normal curve.
        let score = abs(atanh(correlation)) * freedom.squareRoot()
        return Link(correlation: correlation, chance: erfc(score / 2.0.squareRoot()))
    }

    /// Positions in sorted order. Equal values share their average position.
    static func ranks(_ values: [Double]) -> [Double] {
        let order = values.indices.sorted { values[$0] < values[$1] }
        var ranks = Array(repeating: 0.0, count: values.count)
        var start = 0
        while start < order.count {
            var end = start
            while end + 1 < order.count, values[order[end + 1]] == values[order[start]] {
                end += 1
            }
            order[start ... end].forEach { ranks[$0] = Double(start + end) / 2 }
            start = end + 1
        }
        return ranks
    }

    /// Unit vectors for the weekend and for time passing.
    private static func basis(days: [Int], isWeekend: [Bool]) -> [[Double]] {
        let weekend = standardized(isWeekend.map { $0 ? 1 : 0 })
        let found = [weekend].compactMap(\.self)
        let time = standardized(removing(found, from: days.map(Double.init)))
        return found + [time].compactMap(\.self)
    }

    private static func removing(_ basis: [[Double]], from values: [Double]) -> [Double] {
        basis.reduce(values) { rest, axis in
            let amount = dot(rest, axis)
            return zip(rest, axis).map { $0 - amount * $1 }
        }
    }

    /// Centred, with length one. Nil when nothing varies.
    private static func standardized(_ values: [Double]) -> [Double]? {
        let mean = values.reduce(0, +) / Double(max(values.count, 1))
        let centred = values.map { $0 - mean }
        let length = dot(centred, centred).squareRoot()
        return length > 1e-6 ? centred.map { $0 / length } : nil
    }

    private static func dot(_ one: [Double], _ two: [Double]) -> Double {
        zip(one, two).reduce(0) { $0 + $1.0 * $1.1 }
    }

    /// How many real days stand for one independent day. One when days do not resemble their neighbours.
    private static func sharedMemory(_ one: [Double], _ two: [Double], days: [Int]) -> Double {
        let position = Dictionary(uniqueKeysWithValues: days.enumerated().map { ($0.element, $0.offset) })
        let sum = (1 ... 10).reduce(0.0) { total, lag in
            var first = 0.0
            var second = 0.0
            for (index, day) in days.enumerated() {
                guard let later = position[day + lag] else { continue }
                first += one[index] * one[later]
                second += two[index] * two[later]
            }
            return total + first * second
        }
        return max(1, 1 + 2 * sum)
    }
}
