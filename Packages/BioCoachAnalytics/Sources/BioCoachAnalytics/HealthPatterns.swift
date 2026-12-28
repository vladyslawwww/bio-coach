public import BioCoachDomain
import Foundation

public extension CausalityCorrelationEngine {
    /// Compares observations across calendar-adjacent days with enough data in both groups.
    func analyzeHealthPatterns(snapshots: [DailyHealthSnapshot]) -> [CorrelationFinding] {
        let ordered = snapshots.sorted { ($0.day, $0.id) < ($1.day, $1.id) }
        let pairs = zip(ordered, ordered.dropFirst()).filter { areConsecutive($0.day, $1.day) }
        return [
            analyzeLateBedtimeGymSkip(snapshots: ordered),
            bedtimeRIR(pairs),
            proteinStrength(pairs, changes: StrengthTrend.changes(in: ordered)),
            checkInConsistency(pairs, rule: .lowMood, trigger: { $0.moodScore <= 2 }),
            checkInConsistency(pairs, rule: .highStress, trigger: { $0.stressScore >= 4 }),
        ].compactMap(\.self)
    }
}

private extension CausalityCorrelationEngine {
    typealias DayPair = (DailyHealthSnapshot, DailyHealthSnapshot)

    func bedtimeRIR(_ pairs: [DayPair]) -> CorrelationFinding? {
        let samples = pairs.compactMap { previous, today -> ObservedComparison.Sample? in
            let overnight = previous.sleep?.attributedToWakeDay == true ? nil : previous.sleep
            let sleep = today.sleep?.attributedToWakeDay == true ? today.sleep : overnight
            guard let sleep, sleep.bedtimeHour24.isFinite else { return nil }
            let ratings = today.workouts.flatMap(\.sets).map(\.rir)
            guard !ratings.isEmpty else { return nil }
            return .init(
                isExposed: sleep.bedtimeHour24 > lateBedtimeThresholdHour24,
                outcome: Double(ratings.reduce(0, +)) / Double(ratings.count)
            )
        }
        return ObservedComparison(
            id: "late-bedtime-rir",
            trigger: "Bedtime after \(lateBedtimeThresholdHour24.formatted(.number))",
            nudge: "Try a consistent wind-down time before your next strength session.",
            minimumDifference: 1
        ).finding(samples: samples, minimumPairs: minimumSamplePairs) {
            "Next-day average RIR was \(ObservedComparison.changeDescription($0))"
        }
    }

    func proteinStrength(_ pairs: [DayPair], changes: [String: Double]) -> CorrelationFinding? {
        let samples = pairs.compactMap { previous, today -> ObservedComparison.Sample? in
            guard let nutrition = previous.nutrition, let change = changes[today.id] else { return nil }
            return .init(isExposed: nutrition.proteinGrams >= nutrition.targetProteinGrams, outcome: change)
        }
        return ObservedComparison(
            id: "protein-strength",
            trigger: "Protein target met",
            nudge: "Plan one protein source you already enjoy before your next workout.",
            minimumDifference: 0.05
        ).finding(samples: samples, minimumPairs: minimumSamplePairs) {
            let magnitude = String(format: "%.1f", abs($0) * 100)
            let direction = $0 < 0 ? "lower" : "higher"
            return "Next-day change in estimated strength was \(magnitude) percentage points \(direction)"
        }
    }

    func checkInConsistency(
        _ pairs: [DayPair],
        rule: ObservedComparison,
        trigger: (MoodCheckIn) -> Bool
    ) -> CorrelationFinding? {
        let samples = pairs.compactMap { previous, today -> ObservedComparison.Sample? in
            guard let mood = previous.mood else { return nil }
            return .init(isExposed: trigger(mood), outcome: today.didTrain ? 0 : 1)
        }
        return rule.finding(samples: samples, minimumPairs: minimumSamplePairs) {
            let magnitude = String(format: "%.0f", abs($0) * 100)
            let direction = $0 < 0 ? "lower" : "higher"
            return "Next-day rate without a logged workout was \(magnitude) percentage points \(direction)"
        }
    }
}

private extension ObservedComparison {
    static let lowMood = Self(
        id: "low-mood-training",
        trigger: "Mood rated 1 or 2 out of 5",
        nudge: "Keep a short session available for tomorrow.",
        minimumDifference: 0.20
    )

    static let highStress = Self(
        id: "high-stress-training",
        trigger: "Stress rated 4 or 5 out of 5",
        nudge: "Pick a time for an easy walk or a short session.",
        minimumDifference: 0.20
    )
}
