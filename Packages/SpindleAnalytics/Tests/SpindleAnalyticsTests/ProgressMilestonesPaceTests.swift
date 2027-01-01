import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Milestone pace and date range adaptation")
struct ProgressMilestonesPaceTests {
    private static let now = Date(timeIntervalSince1970: 1_775_131_200)

    private static var calendar: Calendar {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .gmt
        return cal
    }

    private static func day(_ offset: Int) -> Date {
        let base = calendar.startOfDay(for: now)
        let shifted = calendar.date(byAdding: .day, value: offset, to: base) ?? base
        return shifted.addingTimeInterval(12 * 3600)
    }

    private static func set(_ name: String, kg: Double) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: name,
            loadKg: kg,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
    }

    private static func weighIn(_ kg: Double, offset: Int) throws -> MeasurementCheckIn {
        let id = UUID()
        let date = day(offset)
        let reading = try BodyMeasurementReading(
            checkInID: id, kind: .weight, value: kg, recordedAt: date, source: .manualEntry
        )
        return MeasurementCheckIn(id: id, scheduledAt: date, readings: [reading])
    }

    @Test("AC-3: slower recent weeks push workout date ranges further out")
    func slowerWeeksMoveWorkoutDatesOut() throws {
        let work = try Self.set("Squat", kg: 100)
        let offsets = [
            -55, -53, -51, -48, -46, -44, -41, -39, -37, -34, -32, -30,
            -27, -25, -23, -20, -18, -16, -13, -11, -9, -6, -4, -2,
        ]
        let steady = Array(offsets.suffix(20)).map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 40, sets: [work])
        }
        let slower = ([-90, -88, -86, -84, -82, -80] + Array(offsets.prefix(14))).map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 40, sets: [work])
        }
        let steadyReport = ProgressMilestones(input: HistoricalAnalytics3DEngine.Input.fixture(
            workouts: steady, now: Self.now, calendar: Self.calendar
        ))
        let slowerReport = ProgressMilestones(input: HistoricalAnalytics3DEngine.Input.fixture(
            workouts: slower, now: Self.now, calendar: Self.calendar
        ))
        let steadyDates = try #require(steadyReport.items.first { $0.kind == .workouts }?.expectedDates)
        let slowerDates = try #require(slowerReport.items.first { $0.kind == .workouts }?.expectedDates)
        #expect(slowerDates.lowerBound > steadyDates.lowerBound)
        #expect(slowerDates.upperBound > steadyDates.upperBound)
    }

    @Test("AC-3: slower recent weeks push body goal dates out")
    func slowerWeeksMoveBodyDatesOut() throws {
        let goal = try BodyGoal(
            measure: .weight, start: 85.0, startedOn: Self.day(-56), target: 78.0, pacePerWeek: 0.5
        )
        let steadyWeights = try [(-42, 85.0), (-28, 84.0), (-14, 83.0), (0, 82.0)]
            .map { try Self.weighIn($1, offset: $0) }
        let stalledWeights = try [(-42, 85.0), (-28, 82.5), (-14, 82.0), (0, 82.0)]
            .map { try Self.weighIn($1, offset: $0) }
        let steadyBody = ProgressMilestones(
            input: HistoricalAnalytics3DEngine.Input.fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: steadyWeights),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: goal
        )
        let stalledBody = ProgressMilestones(
            input: HistoricalAnalytics3DEngine.Input.fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: stalledWeights),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: goal
        )
        let steadyDates = try #require(steadyBody.items.first { $0.kind == .bodyGoal }?.expectedDates)
        let stalledDates = try #require(stalledBody.items.first { $0.kind == .bodyGoal }?.expectedDates)
        #expect(stalledDates.lowerBound >= steadyDates.lowerBound)
        #expect(stalledDates.upperBound > steadyDates.upperBound)
    }

    @Test("AC-3: too little evidence or flat progress leaves estimates open")
    func thinEvidenceAndNoProgressLeaveOpen() throws {
        let shortWorkouts = try [-2, 0].map {
            try WorkoutSession(
                startedAt: Self.day($0), durationMinutes: 30, sets: [Self.set("Row", kg: 50)]
            )
        }
        let flatWeights = try [(-28, 82.0), (-14, 82.0), (0, 82.2)]
            .map { try Self.weighIn($1, offset: $0) }
        let goal = try BodyGoal(
            measure: .weight, start: 85.0, startedOn: Self.day(-30), target: 78.0, pacePerWeek: 0.5
        )
        let fewSteps = [-10, 0].map { offset -> DailyHealthSnapshot in
            let date = Self.day(offset)
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: date, calendar: Self.calendar),
                day: date,
                steps: 8000,
                activeEnergyKcal: 300
            )
        }
        let report = ProgressMilestones(
            input: HistoricalAnalytics3DEngine.Input(
                workouts: shortWorkouts,
                healthSnapshots: fewSteps,
                wellnessSnapshot: WellnessRoutineSnapshot(),
                measurements: MeasurementCheckInSnapshot(checkIns: flatWeights),
                cardio: [],
                referenceDate: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: goal
        )
        #expect(!report.items.isEmpty)
        for item in report.items {
            #expect(item.expectedDates == nil)
        }
    }

    @Test("AC-3: flat lift stays open and values above the table keep stepping cleanly")
    func flatLiftAndThresholdsAboveTable() throws {
        let flatLift = try [-28, -14, 0].map {
            try WorkoutSession(
                startedAt: Self.day($0), durationMinutes: 40, sets: [Self.set("Deadlift", kg: 325)]
            )
        }
        let report = ProgressMilestones(input: HistoricalAnalytics3DEngine.Input.fixture(
            workouts: flatLift, now: Self.now, calendar: Self.calendar
        ))
        let lift = try #require(report.items.first { $0.kind == .lift })
        #expect(lift.target == 340)
        #expect(lift.remaining == 15)
        #expect(lift.earned.last == 320)
        #expect(lift.expectedDates == nil)
    }
}
