import BioCoachDomain
import Foundation
import Testing

@Suite("Training progression and gym ROI")
struct TrainingProgressionTests {
    private func session(
        day: TimeInterval,
        exercise: String = "Back Squat",
        loadKg: Double,
        reps: Int,
        rir: Int,
        isMVS: Bool = false
    ) throws -> WorkoutSession {
        let set = try ExerciseSetLog(
            exerciseName: exercise,
            loadKg: loadKg,
            reps: reps,
            rir: rir,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        return WorkoutSession(
            startedAt: Date(timeIntervalSince1970: day),
            durationMinutes: 45,
            sets: [set],
            isMinimumViableSession: isMVS
        )
    }

    @Test("AC-3: no history calibrates without inventing a load")
    func calibratesWithoutHistory() {
        let recommendation = TrainingProgressionEngine.recommend(history: [])

        #expect(recommendation.action == .calibrate)
        #expect(recommendation.target.loadKg == nil)
        #expect(recommendation.target.reps == 10)
        #expect(recommendation.target.sets == 3)
        #expect(recommendation.basedOnSessionCount == 0)
        #expect(!recommendation.isOverridden)
    }

    @Test("AC-3: top of rep range near failure adds a conservative load increment")
    func progressesLoadAtTopOfRepRange() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 100, reps: 12, rir: 1)]
        let recommendation = TrainingProgressionEngine.recommend(history: history)

        #expect(recommendation.action == .progressLoad)
        #expect(recommendation.target.loadKg == 102.5)
        #expect(recommendation.target.reps == 8)
        #expect(recommendation.target.sets == 3)
        #expect(recommendation.basedOnSessionCount == 1)
        #expect(recommendation.explanation.contains("2.5 kg"))
    }

    @Test("AC-3: mid-range reps near failure keep load and add reps")
    func addsRepsMidRange() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 80, reps: 9, rir: 2)]
        let recommendation = TrainingProgressionEngine.recommend(history: history)

        #expect(recommendation.action == .addReps)
        #expect(recommendation.target.loadKg == 80)
        #expect(recommendation.target.reps == 11)
    }

    @Test("AC-3: low effort RIR holds load instead of adding weight")
    func holdsLoadWhenFarFromFailure() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 80, reps: 10, rir: 6)]
        let recommendation = TrainingProgressionEngine.recommend(history: history)

        #expect(recommendation.action == .holdLoad)
        #expect(recommendation.target.loadKg == 80)
        #expect(recommendation.target.reps == 10)
        #expect(recommendation.explanation.contains("RIR"))
    }

    @Test("AC-3: bodyweight sets progress by reps and never by negative load")
    func bodyweightProgressesByReps() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 0, reps: 12, rir: 1)]
        let recommendation = TrainingProgressionEngine.recommend(history: history)

        #expect(recommendation.action == .addReps)
        #expect(recommendation.target.loadKg == 0)
        #expect(recommendation.target.reps == 14)
    }

    @Test("AC-3: elevated soreness reduces volume and holds load")
    func reducesVolumeOnSoreness() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 100, reps: 10, rir: 2)]
        let feedback = TrainingRecoveryFeedback(soreness: 4, energy: 4)
        let recommendation = TrainingProgressionEngine.recommend(history: history, feedback: feedback)

        #expect(recommendation.action == .reduceVolume)
        #expect(recommendation.target.loadKg == 100)
        #expect(recommendation.target.sets == 2)
    }

    @Test("AC-3: severe recovery deficit deloads by ten percent")
    func deloadsOnSevereDeficit() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 100, reps: 10, rir: 2)]
        let feedback = TrainingRecoveryFeedback(soreness: 5, energy: 1)
        let recommendation = TrainingProgressionEngine.recommend(history: history, feedback: feedback)

        #expect(recommendation.action == .deload)
        #expect(recommendation.target.loadKg == 90)
        #expect(recommendation.target.sets == 2)
    }

    @Test("AC-3: MVS caps volume at two sets on every path")
    func minimumViableCapsVolume() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 100, reps: 12, rir: 1)]
        let progressed = TrainingProgressionEngine.recommend(history: history, isMinimumViableSession: true)
        let calibrated = TrainingProgressionEngine.recommend(history: [], isMinimumViableSession: true)
        let feedback = TrainingRecoveryFeedback(soreness: 5, energy: 1)
        let deloaded = TrainingProgressionEngine.recommend(
            history: history,
            feedback: feedback,
            isMinimumViableSession: true
        )

        #expect(progressed.target.sets == 2)
        #expect(calibrated.target.sets == 2)
        #expect(deloaded.target.sets == 1)
    }

    @Test("AC-3: user override keeps the deterministic reasoning visible")
    func overrideKeepsReasoning() throws {
        let history = try [session(day: 1_760_000_000, loadKg: 100, reps: 12, rir: 1)]
        let recommendation = TrainingProgressionEngine.recommend(history: history)
        let overridden = recommendation.overridden(loadKg: 95, reps: 10, sets: 4)

        #expect(overridden.isOverridden)
        #expect(overridden.target.loadKg == 95)
        #expect(overridden.target.reps == 10)
        #expect(overridden.target.sets == 4)
        #expect(overridden.explanation.contains("override"))
        #expect(overridden.action == recommendation.action)
    }

    @Test("AC-2: gym ROI counts only completed sessions inside the month")
    func gymROICountsSessionsInPeriod() throws {
        let monthStart = Date(timeIntervalSince1970: 1_759_459_200)
        let period = DateInterval(start: monthStart, duration: 30 * 24 * 60 * 60)
        let inside = try session(
            day: monthStart.timeIntervalSince1970 + 86400,
            loadKg: 100,
            reps: 8,
            rir: 2
        )
        let secondInside = try session(
            day: monthStart.timeIntervalSince1970 + 2 * 86400,
            exercise: "Bench Press",
            loadKg: 70,
            reps: 8,
            rir: 2
        )
        let outside = try session(
            day: monthStart.timeIntervalSince1970 - 86400,
            loadKg: 100,
            reps: 8,
            rir: 2
        )

        let roi = GymMembershipROI.from(
            sessions: [inside, secondInside, outside],
            monthlyFee: 120,
            currencyCode: "PLN",
            period: period
        )

        #expect(roi.visitsInPeriod == 2)
        #expect(roi.costPerVisit == 60)
    }

    @Test("AC-2: zero visits keeps cost per visit undefined")
    func gymROIWithoutVisits() {
        let period = DateInterval(start: Date(timeIntervalSince1970: 1_759_459_200), duration: 86400)
        let roi = GymMembershipROI.from(
            sessions: [],
            monthlyFee: 120,
            currencyCode: "PLN",
            period: period
        )

        #expect(roi.visitsInPeriod == 0)
        #expect(roi.costPerVisit == nil)
    }

    @Test("AC-3: recommendations stay inside safe bounds for every RIR and recovery pair")
    func recommendationInvariants() throws {
        for rir in 0 ... 10 {
            for soreness in 1 ... 5 {
                for energy in 1 ... 5 {
                    let history = try [session(day: 1_760_000_000, loadKg: 50, reps: 10, rir: rir)]
                    let feedback = TrainingRecoveryFeedback(soreness: soreness, energy: energy)
                    let recommendation = TrainingProgressionEngine.recommend(
                        history: history,
                        feedback: feedback
                    )

                    #expect(recommendation.target.sets >= 1)
                    #expect(recommendation.target.sets <= 3)
                    #expect(recommendation.target.reps >= 1)
                    #expect((recommendation.target.loadKg ?? 0) >= 0)
                    #expect(!recommendation.explanation.isEmpty)
                }
            }
        }
    }

    @Test("AC-3: sorts history chronologically so latest session takes precedence")
    func sortsHistoryChronologically() throws {
        let earlier = try session(day: 1_760_000_000, loadKg: 80, reps: 8, rir: 2)
        let later = try session(day: 1_760_100_000, loadKg: 100, reps: 12, rir: 1)
        let recommendation = TrainingProgressionEngine.recommend(history: [later, earlier])

        #expect(recommendation.action == .progressLoad)
        #expect(recommendation.target.loadKg == 102.5)
        #expect(recommendation.basedOnSessionCount == 2)
    }
}
