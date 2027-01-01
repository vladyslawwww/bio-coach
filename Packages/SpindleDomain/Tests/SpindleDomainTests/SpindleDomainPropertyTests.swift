import Foundation
import SpindleDomain
import SpindleTestSupport
import Testing

private struct StimulusPairSample: Sendable {
    let loadKg: Double
    let reps: Int
    let rir: Int
    let lowMMC: Int
    let highMMC: Int
    let lowTension: Int
    let highTension: Int

    static func generate(_ rng: inout SeededGenerator) -> Self {
        let mmcA = rng.nextInt(in: 1 ... 5)
        let mmcB = rng.nextInt(in: 1 ... 5)
        let tenA = rng.nextInt(in: 1 ... 5)
        let tenB = rng.nextInt(in: 1 ... 5)
        return Self(
            loadKg: rng.nextDouble(in: 0 ... 300),
            reps: rng.nextInt(in: 1 ... 30),
            rir: rng.nextInt(in: 0 ... 10),
            lowMMC: min(mmcA, mmcB),
            highMMC: max(mmcA, mmcB),
            lowTension: min(tenA, tenB),
            highTension: max(tenA, tenB)
        )
    }
}

@Suite("SpindleDomain Property Invariants")
struct SpindleDomainPropertyTests {
    @Test("AC-DOMAIN-2: ExerciseSetLog stimulusQuality is bounded in 0...1 and monotonic in MMC and tension")
    func stimulusQualityMonotonicityInvariant() throws {
        try checkProperty(
            "ExerciseSetLog stimulus monotonicity",
            trials: 150,
            seed: 101,
            generate: StimulusPairSample.generate,
            predicate: { sample in
                let weaker = try ExerciseSetLog(
                    exerciseName: "Cable Row",
                    loadKg: sample.loadKg,
                    reps: sample.reps,
                    rir: sample.rir,
                    mindMuscleConnection: sample.lowMMC,
                    perceivedTension: sample.lowTension
                )
                let stronger = try ExerciseSetLog(
                    exerciseName: "Cable Row",
                    loadKg: sample.loadKg,
                    reps: sample.reps,
                    rir: sample.rir,
                    mindMuscleConnection: sample.highMMC,
                    perceivedTension: sample.highTension
                )
                return weaker.stimulusQuality >= 0.0
                    && stronger.stimulusQuality <= 1.0
                    && stronger.stimulusQuality >= weaker.stimulusQuality
                    && stronger.estimatedOneRepMaxKg.isFinite
                    && stronger.estimatedOneRepMaxKg >= sample.loadKg
            }
        )
    }

    @Test("AC-DOMAIN-3: GymMembershipROI costPerVisit decreases strictly as visits increase")
    func gymROIMonotonicityInvariant() throws {
        try checkProperty(
            "GymMembershipROI cost per visit decreases with visits",
            trials: 120,
            seed: 77,
            generate: { rng in
                (fee: rng.nextDouble(in: 10 ... 1000), visits: rng.nextInt(in: 1 ... 40))
            },
            predicate: { sample in
                let lower = GymMembershipROI(
                    monthlyFee: sample.fee,
                    currencyCode: "PLN",
                    visitsInPeriod: sample.visits
                )
                let higher = GymMembershipROI(
                    monthlyFee: sample.fee,
                    currencyCode: "PLN",
                    visitsInPeriod: sample.visits + 1
                )
                guard let costLow = lower.costPerVisit, let costHigh = higher.costPerVisit else {
                    return false
                }
                return costHigh < costLow && costHigh > 0
            }
        )
    }
}
