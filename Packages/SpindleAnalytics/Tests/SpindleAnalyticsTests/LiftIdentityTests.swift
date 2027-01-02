import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Which sets belong to the same lift")
struct LiftIdentityTests {
    private func set(_ name: String, id: String? = nil, kg: Double) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: name,
            exerciseID: id,
            loadKg: kg,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
    }

    @Test("A name without an ID never joins another lift whose ID spells the same")
    func namesAndIDsStayApart() throws {
        let now = Date(timeIntervalSince1970: 1_775_131_200)
        let workout = try WorkoutSession(
            startedAt: now.addingTimeInterval(-7 * 86400),
            durationMinutes: 40,
            sets: [set("Deadlift", kg: 150), set("Romanian Deadlift", id: "deadlift", kg: 70)]
        )
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        let report = ProgressMilestones(input: .fixture(workouts: [workout], now: now, calendar: calendar))
        let titles = Set(report.items.filter { $0.kind == .lift }.map(\.title))
        #expect(titles == ["160 kg Deadlift", "80 kg Romanian Deadlift"])
    }
}
