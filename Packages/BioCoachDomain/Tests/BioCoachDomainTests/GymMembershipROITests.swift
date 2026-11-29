import BioCoachDomain
import Foundation
import Testing

@Suite("Gym membership ROI")
struct GymMembershipROITests {
    private func session(
        day: TimeInterval,
        exercise: String = "Back Squat",
        loadKg: Double = 100
    ) throws -> WorkoutSession {
        let set = try ExerciseSetLog(
            exerciseName: exercise,
            loadKg: loadKg,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        return WorkoutSession(
            startedAt: Date(timeIntervalSince1970: day),
            durationMinutes: 45,
            sets: [set]
        )
    }

    @Test("AC-2: gym ROI uses half-open interval [start, end) so next-month midnight is excluded")
    func gymROICountsHalfOpenMonthPeriod() throws {
        let monthStart = Date(timeIntervalSince1970: 1_759_276_800)
        let nextMonthStart = Date(timeIntervalSince1970: 1_761_955_200)
        let currentMonth = DateInterval(start: monthStart, end: nextMonthStart)
        let nextMonth = DateInterval(start: nextMonthStart, duration: 30 * 86400)

        let sessions = try [
            session(day: monthStart.timeIntervalSince1970 - 1),
            session(day: monthStart.timeIntervalSince1970),
            session(day: nextMonthStart.timeIntervalSince1970 - 1, exercise: "Bench Press", loadKg: 70),
            session(day: nextMonthStart.timeIntervalSince1970, exercise: "Deadlift", loadKg: 120),
        ]

        let currentROI = GymMembershipROI.from(
            sessions: sessions,
            monthlyFee: 120,
            currencyCode: "PLN",
            period: currentMonth
        )
        let nextROI = GymMembershipROI.from(
            sessions: sessions,
            monthlyFee: 120,
            currencyCode: "PLN",
            period: nextMonth
        )

        #expect(currentROI.visitsInPeriod == 2)
        #expect(currentROI.costPerVisit == 60)
        #expect(nextROI.visitsInPeriod == 1)
        #expect(nextROI.costPerVisit == 120)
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
}
