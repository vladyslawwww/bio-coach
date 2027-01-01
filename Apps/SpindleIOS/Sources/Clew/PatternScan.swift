import SpindleAnalytics
import SpindleDomain

/// Looks for patterns whenever health data or workouts change, off the main thread.
@MainActor
enum PatternScan {
    /// Kept in memory only, so Clew opens with the patterns the background scan already found.
    private static var last: (input: PatternFinder.Input, found: [CorrelationFinding])?

    static func patterns(in input: PatternFinder.Input) async -> [CorrelationFinding] {
        if let last, last.input == input {
            return last.found
        }
        let found = await Task.detached { PatternFinder().patterns(in: input) }.value
        last = (input, found)
        return found
    }
}
