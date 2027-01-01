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
    /// Days that resemble their neighbours, or come back in cycles, count as fewer independent days.
    static func link(_ first: [Double], _ second: [Double], days: [Int], isWeekend: [Bool]) -> Link? {
        let shared = basis(days: days, isWeekend: isWeekend)
        guard
            let one = standardized(removing(shared, from: ranks(first))),
            let two = standardized(removing(shared, from: ranks(second)))
        else { return nil }
        let correlation = dot(one, two)
        // Too weak to report, so the slow part below would change nothing.
        guard abs(correlation) >= PatternFinder.minimumCorrelation else {
            return Link(correlation: correlation, chance: 1)
        }
        let (first, second) = (DayLine(one, days: days), DayLine(two, days: days))
        let memory = max(1, neighbourMemory(first, second), cycleMemory(first, second))
        let freedom = Double(days.count) / memory - 3 - Double(shared.count)
        guard freedom > 1 else { return nil }
        let score = abs(correlation) * freedom.squareRoot()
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

    // MARK: - Memory: how many real days stand for one independent day

    /// From how much each day resembles the ten after it (Bartlett's formula).
    private static func neighbourMemory(_ one: DayLine, _ two: DayLine) -> Double {
        1 + 2 * (1 ... 10).reduce(0.0) { $0 + one.similarity(after: $1) * two
            .similarity(after: $1)
        }
    }

    /// From how well the two match when one is moved by days or months, where a real link cannot be.
    ///
    /// Two unrelated cycles of the same length match about as well after any move, so matching unmoved
    /// says little.
    private static func cycleMemory(_ one: DayLine, _ two: DayLine) -> Double {
        let furthest = one.values.count - 7
        // Even steps could keep pace with a cycle, so a long history is sampled by the golden ratio.
        let moves = furthest <= 100 ? Array(4 ..< max(4, furthest + 4)) : (0 ..< 100).map {
            4 + Int((Double($0) * 0.618034).truncatingRemainder(dividingBy: 1) * Double(furthest))
        }
        var squares = 0.0
        var expected = 0.0
        var counted = 0.0
        for move in moves {
            let (sum, pairs) = one.match(two, movedBy: move)
            guard pairs >= 10 else { continue }
            squares += (sum * one.days / pairs) * (sum * one.days / pairs)
            expected += 1 / pairs
            counted += 1
        }
        // Too few days in common after a move to tell, so nothing is claimed.
        guard counted >= 8 else { return one.days }
        return one.days * (squares - expected) / counted + 1
    }
}

/// Unit-length values placed on consecutive calendar days, with zero where a day is missing.
private struct DayLine {
    let values: [Double]
    let days: Double
    private let isKnown: [Double]

    init(_ known: [Double], days: [Int]) {
        let first = days.first ?? 0
        var values = Array(repeating: 0.0, count: (days.last ?? 0) - first + 1)
        var isKnown = values
        for (day, value) in zip(days, known) {
            values[day - first] = value
            isKnown[day - first] = 1
        }
        self.values = values
        self.isKnown = isKnown
        self.days = Double(days.count)
    }

    /// Sum of products with the other line moved in a circle, and the number of days both have then.
    func match(_ other: Self, movedBy move: Int) -> (sum: Double, pairs: Double) {
        var (sum, pairs) = (0.0, 0.0)
        for index in values.indices {
            let moved = (index + move) % values.count
            sum += values[index] * other.values[moved]
            pairs += isKnown[index] * other.isKnown[moved]
        }
        return (sum, pairs)
    }

    /// Correlation between days this far apart, whatever share of them is missing.
    func similarity(after lag: Int) -> Double {
        var (sum, pairs) = (0.0, 0.0)
        for index in values.indices.dropLast(lag) {
            sum += values[index] * values[index + lag]
            pairs += isKnown[index] * isKnown[index + lag]
        }
        return pairs > 0 ? sum * days / pairs : 0
    }
}
