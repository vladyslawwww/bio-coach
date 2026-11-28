import BioCoachDomain
import BioCoachSync
import BioCoachTestSupport
import Foundation
import Testing

@Suite("BioCoachSync Property Invariants")
struct BioCoachSyncPropertyTests {
    @Test("AC-SYNC-1: HealthSnapshotMerger is idempotent and never duplicates workout IDs")
    func mergerIdempotencyProperty() throws {
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let workoutIdA = UUID()
        let workoutIdB = UUID()
        let merger = HealthSnapshotMerger()

        try checkProperty(
            "HealthSnapshotMerger idempotency",
            trials: 100,
            seed: 909,
            generate: { rng in
                let count = rng.nextInt(in: 1 ... 8)
                return (0 ..< count).map { _ in
                    let dayOffset = rng.nextInt(in: 0 ... 2)
                    let workouts = rng.nextBool()
                        ? [
                            WorkoutSession(
                                id: rng.nextBool() ? workoutIdA : workoutIdB,
                                startedAt: baseDate,
                                durationMinutes: 30,
                                sets: []
                            ),
                        ]
                        : []
                    return DailyHealthSnapshot(
                        id: "2026-11-1\(dayOffset)",
                        day: baseDate.addingTimeInterval(Double(dayOffset) * 86400),
                        steps: rng.nextInt(in: 0 ... 15000),
                        activeEnergyKcal: rng.nextInt(in: 0 ... 1200),
                        workouts: workouts
                    )
                }
            },
            predicate: { raw in
                let once = merger.merge(raw)
                let twice = merger.merge(once)
                let noDuplicateWorkouts = once.allSatisfy { day in
                    Set(day.workouts.map(\.id)).count == day.workouts.count
                }
                return once == twice && noDuplicateWorkouts
            }
        )
    }
}
