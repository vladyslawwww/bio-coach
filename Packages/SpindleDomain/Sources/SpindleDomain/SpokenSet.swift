import Foundation

/// A strength set as someone says it: "bench 80 for 8, two in reserve", "przysiad sto na pięć",
/// "жим лежачи 80 по 8".
/// Anything not said, or said in a way that reads twice, is nil.
public struct SpokenSet: Equatable, Sendable {
    /// What is left after the numbers, in the speaker's own words. Empty when no exercise was named.
    public let exercise: String
    public let loadKg: Double?
    public let reps: Int?
    /// Reps in reserve.
    public let rir: Int?
    public let isWarmup: Bool

    public var isEmpty: Bool {
        loadKg == nil && reps == nil && rir == nil && exercise.isEmpty
    }

    public init(_ text: String) {
        var reading = SpokenSetReading(SpokenText(text).tokens)
        isWarmup = reading.takeWarmup()
        rir = reading.takeReserve()
        reading.dropSetCount()
        let load = reading.takeLoad()
        let reps = reading.takeReps()
        let rest = reading.takeRest(load: load, reps: reps)
        loadKg = rest.load.flatMap { (0 ... 500).contains($0) ? ($0 * 100).rounded() / 100 : nil }
        self.reps = rest.reps.flatMap { (1 ... 100).contains($0) ? Int(exactly: $0) : nil }
        exercise = reading.names
    }
}
