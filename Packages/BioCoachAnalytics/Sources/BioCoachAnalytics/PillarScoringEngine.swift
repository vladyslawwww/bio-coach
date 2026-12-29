public import BioCoachDomain
import Foundation

/// Pure deterministic calculator for the five Bio-Coach motivating pillar scores.
public struct PillarScoringEngine: Sendable {
    public let dailyStepGoal: Int
    public let targetWorkoutsPerWeek: Int

    public init(dailyStepGoal: Int = 8000, targetWorkoutsPerWeek: Int = 4) {
        self.dailyStepGoal = max(1, dailyStepGoal)
        self.targetWorkoutsPerWeek = max(1, targetWorkoutsPerWeek)
    }

    public func score(window snapshots: [DailyHealthSnapshot]) -> CoachPillarScores {
        guard !snapshots.isEmpty else {
            return CoachPillarScores(physique: 0, longevity: 0, strength: 0, consistency: 0, readiness: 0)
        }

        return CoachPillarScores(
            physique: calculatePhysiqueScore(snapshots),
            longevity: calculateLongevityScore(snapshots),
            strength: calculateStrengthScore(snapshots),
            consistency: calculateConsistencyScore(snapshots),
            readiness: calculateReadinessScore(snapshots)
        )
    }

    private func calculatePhysiqueScore(_ snapshots: [DailyHealthSnapshot]) -> Int {
        let nutritionDays = snapshots.compactMap(\.nutrition).filter(\.isComplete)
        let proteinAdherence: Double = if nutritionDays.isEmpty {
            0.5
        } else {
            nutritionDays.reduce(0.0) { partial, day in
                partial + min(1.0, day.proteinGrams / day.targetProteinGrams)
            } / Double(nutritionDays.count)
        }

        let workouts = snapshots.flatMap(\.workouts)
        let avgStimulus = workouts.isEmpty
            ? 0.0
            : workouts.reduce(0.0) { $0 + $1.averageStimulusQuality } / Double(workouts.count)

        return Int(((proteinAdherence * 0.55 + avgStimulus * 0.45) * 100.0).rounded())
    }

    private func calculateLongevityScore(_ snapshots: [DailyHealthSnapshot]) -> Int {
        let measuredSteps = snapshots.compactMap(\.measuredSteps)
        let stepRatio: Double = if measuredSteps.isEmpty {
            0.0
        } else {
            measuredSteps.reduce(0.0) { partial, steps in
                partial + min(1.0, Double(steps) / Double(dailyStepGoal))
            } / Double(measuredSteps.count)
        }

        let sleeps = snapshots.compactMap(\.sleep)
        let sleepScore: Double = if sleeps.isEmpty {
            0.5
        } else {
            sleeps.reduce(0.0) { partial, sleep in
                let durationFactor = min(1.0, sleep.durationHours / 7.5)
                let bedtimeFactor = sleep.bedtimeHour24 <= 23.0 ? 1.0 : 0.65
                return partial + (durationFactor * 0.7 + bedtimeFactor * 0.3)
            } / Double(sleeps.count)
        }

        return Int(((stepRatio * 0.45 + sleepScore * 0.55) * 100.0).rounded())
    }

    private func calculateStrengthScore(_ snapshots: [DailyHealthSnapshot]) -> Int {
        let allSets = snapshots.flatMap(\.workouts).flatMap(\.sets)
        guard !allSets.isEmpty else {
            return 0
        }
        let qualityAverage = allSets.reduce(0.0) { $0 + $1.stimulusQuality } / Double(allSets.count)
        let hardSetRatio = Double(allSets.filter { $0.rir <= 3 }.count) / Double(allSets.count)
        return Int(((qualityAverage * 0.6 + hardSetRatio * 0.4) * 100.0).rounded())
    }

    /// ADHD-friendly consistency score: counts Minimum Viable Sessions and avoids zero-reset cliffs.
    private func calculateConsistencyScore(_ snapshots: [DailyHealthSnapshot]) -> Int {
        let weeks = max(1.0, Double(snapshots.count) / 7.0)
        let expectedSessions = Double(targetWorkoutsPerWeek) * weeks
        let completedSessions = Double(snapshots.filter(\.didTrain).count)
        let trainingRatio = min(1.0, completedSessions / expectedSessions)
        let measuredSteps = snapshots.compactMap(\.measuredSteps)
        let activeDaysRatio = if measuredSteps.isEmpty {
            0.0
        } else {
            Double(measuredSteps.count { $0 >= dailyStepGoal / 2 }) / Double(measuredSteps.count)
        }
        return Int(((trainingRatio * 0.65 + activeDaysRatio * 0.35) * 100.0).rounded())
    }

    private func calculateReadinessScore(_ snapshots: [DailyHealthSnapshot]) -> Int {
        let moods = snapshots.compactMap(\.mood)
        guard !moods.isEmpty else {
            return 50
        }
        let normalized = moods.reduce(0.0) { partial, entry in
            let positive = (Double(entry.moodScore) + Double(entry.energyScore)) / 10.0
            let stressPenalty = Double(entry.stressScore - 1) / 4.0 * 0.3
            return partial + max(0.0, positive - stressPenalty)
        } / Double(moods.count)
        return Int((normalized * 100.0).rounded())
    }
}
