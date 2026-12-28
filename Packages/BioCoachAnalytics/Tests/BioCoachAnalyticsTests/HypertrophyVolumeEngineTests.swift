import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Hypertrophy weekly volume landmark analytics")
struct HypertrophyVolumeEngineTests {
    private let referenceDate = Date(timeIntervalSince1970: 1_760_604_800)

    @Test("FAC-1: Counts direct (1.0) and fractional indirect (0.5) hard sets with technique multipliers")
    func fractionalAndTechniqueVolumeAccounting() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current

        let recentSession = try WorkoutSession(
            startedAt: referenceDate,
            durationMinutes: 45,
            sets: [
                makePressSet(rir: 2, technique: .straight),
                makePressSet(rir: 4, technique: .myoRep),
                // Warm-up set at 5 RIR must not count toward hard weekly volume.
                makePressSet(rir: 5, technique: .straight),
                ExerciseSetLog(
                    exerciseName: "Cable Tricep Pushdown",
                    loadKg: 25,
                    reps: 12,
                    rir: 2,
                    mindMuscleConnection: 5,
                    perceivedTension: 5
                ),
            ]
        )
        let staleSession = try WorkoutSession(
            startedAt: referenceDate.addingTimeInterval(-10 * 86400),
            durationMinutes: 40,
            sets: [makePressSet(rir: 2, technique: .straight)]
        )

        let report = HypertrophyVolumeEngine.summarize(
            sessions: [staleSession, recentSession],
            referenceDate: referenceDate,
            calendar: calendar
        )
        let byMuscle = Dictionary(uniqueKeysWithValues: report.muscles.map { ($0.muscleGroup, $0) })

        #expect(report.totalHardSets == 3)
        #expect(report.averageStimulusQuality > 0.85)
        #expect(report.musclesOverMRV.isEmpty)
        // Exact direct chest: 1.0 + 1.0 = 2.0 (technique-weighted reported separately as 2.25).
        #expect(byMuscle[.chest]?.directSets == 2.0)
        #expect(byMuscle[.chest]?.techniqueWeightedSets == 2.25)
        #expect(byMuscle[.chest]?.averageRIR == 3.0)
        #expect((byMuscle[.chest]?.averageStimulusQuality ?? 0) > 0.8)
        // Triceps gets exact 1.0 direct + 1.0 indirect (2 x 0.5) = 2.0 effective sets.
        #expect(byMuscle[.triceps]?.directSets == 1.0)
        #expect(byMuscle[.triceps]?.indirectSets == 1.0)
        #expect(byMuscle[.triceps]?.effectiveSets == 2.0)
        #expect(byMuscle[.triceps]?.techniqueWeightedSets == 2.13)
        #expect(byMuscle[.calves]?.averageStimulusQuality == 0)
        #expect(byMuscle[.calves]?.averageRIR == 0)
        #expect(byMuscle[.chest]?.zone == .belowMV)
        #expect(!report.musclesUnderMEV.contains(.calves))
    }

    @Test("FAC-1: Flags muscles exceeding custom MRV threshold")
    func overMRVDetection() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let session = try WorkoutSession(
            startedAt: referenceDate.addingTimeInterval(-3600),
            durationMinutes: 30,
            sets: [
                makePressSet(rir: 2, technique: .straight),
                makePressSet(rir: 1, technique: .myoRep),
                makePressSet(rir: 1, technique: .straight),
            ]
        )
        let overReport = HypertrophyVolumeEngine.summarize(
            sessions: [session],
            referenceDate: referenceDate,
            calendar: calendar,
            customLandmarks: [.chest: VolumeLandmarks(mv: 0, mev: 1, mavLow: 1, mavHigh: 2, mrv: 2)]
        )
        #expect(overReport.musclesOverMRV == [.chest])
    }

    private func makePressSet(rir: Int, technique: SetTechnique) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: "Incline Dumbbell Press",
            loadKg: 32,
            reps: 10,
            rir: rir,
            mindMuscleConnection: 4,
            perceivedTension: 5,
            technique: technique
        )
    }

    @Test("FAC-1: Classifies exact MV, MEV, MAV, and MRV landmark boundaries")
    func landmarkZoneBoundaries() {
        let landmarks = VolumeLandmarks(mv: 4, mev: 8, mavLow: 12, mavHigh: 18, mrv: 22)
        #expect(HypertrophyVolumeEngine.classify(effectiveSets: 3.9, landmarks: landmarks) == .belowMV)
        #expect(HypertrophyVolumeEngine.classify(effectiveSets: 4.0, landmarks: landmarks) == .maintenance)
        #expect(HypertrophyVolumeEngine.classify(effectiveSets: 7.9, landmarks: landmarks) == .maintenance)
        #expect(HypertrophyVolumeEngine.classify(effectiveSets: 8.0, landmarks: landmarks) == .productive)
        #expect(HypertrophyVolumeEngine.classify(effectiveSets: 17.9, landmarks: landmarks) == .productive)
        #expect(HypertrophyVolumeEngine
            .classify(effectiveSets: 18.0, landmarks: landmarks) == .approachingMRV)
        #expect(HypertrophyVolumeEngine
            .classify(effectiveSets: 22.0, landmarks: landmarks) == .approachingMRV)
        #expect(HypertrophyVolumeEngine.classify(effectiveSets: 22.1, landmarks: landmarks) == .exceedsMRV)
    }
}
