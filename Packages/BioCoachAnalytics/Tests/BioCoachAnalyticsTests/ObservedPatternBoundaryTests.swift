import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Test func anObservedDifferenceOfTwentyPointsMeetsTheThreshold() throws {
    let first = Date(timeIntervalSince1970: 1_760_000_000)
    let snapshots = (0 ... 10).map { index in
        let day = first + Double(index * 86400)
        return DailyHealthSnapshot(
            id: String(index),
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: 7, bedtimeHour24: index < 5 ? 24 : 22),
            workouts: index == 1 ? [] : [WorkoutSession(startedAt: day, durationMinutes: 30, sets: [])]
        )
    }
    let finding = try #require(CausalityCorrelationEngine().analyzeLateBedtimeGymSkip(snapshots: snapshots))
    #expect(finding.sampleSize == 10)
    #expect(finding.effectDelta == 0.2)
}

@Test func exactlyMinimumPairsCanProduceAFinding() throws {
    let first = Date(timeIntervalSince1970: 1_760_000_000)
    let snapshots = (0 ... 6).map { index in
        let day = first + Double(index * 86400)
        return DailyHealthSnapshot(
            id: String(index),
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: 7, bedtimeHour24: index < 3 ? 24 : 22),
            workouts: index == 0 || index == 1 || index == 2 ? [] : [WorkoutSession(
                startedAt: day,
                durationMinutes: 30,
                sets: []
            )]
        )
    }
    let finding = try #require(CausalityCorrelationEngine().analyzeLateBedtimeGymSkip(snapshots: snapshots))
    #expect(finding.sampleSize == 6)
}

@Test func exactlyTwoLateAndTwoEarlyGroupsCanProduceAFinding() throws {
    let first = Date(timeIntervalSince1970: 1_760_000_000)
    let snapshots = (0 ... 6).map { index in
        let day = first + Double(index * 86400)
        return DailyHealthSnapshot(
            id: "boundary-\(index)",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: 7, bedtimeHour24: index < 2 ? 24 : 22),
            workouts: index < 2 ? [] : [WorkoutSession(
                startedAt: day,
                durationMinutes: 30,
                sets: []
            )]
        )
    }
    let finding = try #require(CausalityCorrelationEngine().analyzeLateBedtimeGymSkip(snapshots: snapshots))
    #expect(finding.sampleSize == 6)
}

@Test func bedtimeExactlyAtThresholdIsNotLate() {
    let first = Date(timeIntervalSince1970: 1_760_000_000)
    let snapshots = (0 ... 6).map { index in
        let day = first + Double(index * 86400)
        return DailyHealthSnapshot(
            id: "threshold-\(index)",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: 7, bedtimeHour24: index < 3 ? 23 : 22),
            workouts: index < 3 ? [] : [WorkoutSession(
                startedAt: day,
                durationMinutes: 30,
                sets: []
            )]
        )
    }
    #expect(CausalityCorrelationEngine().analyzeLateBedtimeGymSkip(snapshots: snapshots) == nil)
}

@Test func causalityEngineClampsMinimumPairsAndPreservesCustomThreshold() {
    let engine = CausalityCorrelationEngine(
        lateBedtimeThresholdHour24: 24.0,
        minimumSamplePairs: 1
    )
    #expect(engine.minimumSamplePairs == 2)
    #expect(engine.lateBedtimeThresholdHour24 == 24.0)

    let custom = CausalityCorrelationEngine(
        lateBedtimeThresholdHour24: 22.5,
        minimumSamplePairs: 6
    )
    #expect(custom.minimumSamplePairs == 6)
    #expect(custom.lateBedtimeThresholdHour24 == 22.5)
}
