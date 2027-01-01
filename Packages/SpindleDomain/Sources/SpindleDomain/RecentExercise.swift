import Foundation

/// The last working set of an exercise, so the next one starts from a known weight.
public struct RecentExercise: Codable, Equatable, Identifiable, Sendable {
    public let name: String
    public let loadKg: Double
    public let reps: Int
    public let rir: Int

    public var id: String {
        name
    }

    public init(name: String, loadKg: Double, reps: Int, rir: Int) {
        self.name = name
        self.loadKg = loadKg
        self.reps = reps
        self.rir = rir
    }
}

public extension [WorkoutSession] {
    /// Newest first. Warm-ups say nothing about the working weight.
    func recentExercises(limit: Int) -> [RecentExercise] {
        var seen = Set<String>()
        var recent: [RecentExercise] = []
        for session in sorted(by: { $0.startedAt > $1.startedAt }) {
            for set in session.sets.reversed() where !set.isWarmup {
                guard recent.count < limit else { return recent }
                if seen.insert(set.exerciseName.lowercased()).inserted {
                    recent.append(RecentExercise(
                        name: set.exerciseName, loadKg: set.loadKg, reps: set.reps, rir: set.rir
                    ))
                }
            }
        }
        return recent
    }
}
