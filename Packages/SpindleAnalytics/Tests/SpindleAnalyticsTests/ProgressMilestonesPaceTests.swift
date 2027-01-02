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
        let slower = ([-90, -88, -86, -84, -82, -80, -78, -76, -74, -72]
            + [-55, -48, -41, -34, -27, -20, -14, -9, -4, 0]).map {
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

    @Test("MF-1: old lift PR with lower recent sessions uses one baseline and keeps estimate open")
    func oldLiftPRWithLowerRecentLiftsLeavesEstimateOpen() throws {
        let workouts = try [(-120, 100.0), (-28, 80.0), (-21, 82.0), (-14, 85.0), (-7, 88.0)]
            .map { offset, kg in
                try WorkoutSession(
                    startedAt: Self.day(offset), durationMinutes: 40, sets: [Self.set("Bench Press", kg: kg)]
                )
            }
        let report = ProgressMilestones(input: .fixture(
            workouts: workouts, now: Self.now, calendar: Self.calendar
        ))
        let lift = try #require(report.items.first { $0.kind == .lift })
        #expect(lift.start == 0)
        #expect(lift.current == 100)
        #expect(lift.target == 120)
        #expect(lift.remaining == 20)
        #expect(abs(lift.progress - 100.0 / 120.0) < 0.0001)
        #expect(lift.expectedDates == nil)
    }

    @Test("MF-2: earned body goal stays earned after a later weight rebound")
    func earnedBodyGoalSurvivesRebound() throws {
        let goal = try BodyGoal(
            measure: .weight, start: 85.0, startedOn: Self.day(-30), target: 78.0, pacePerWeek: 0.5
        )
        let checkIns = try [(-6, 78.5), (-3, 77.5), (-1, 77.5), (0, 80.0)]
            .map { try Self.weighIn($1, offset: $0) }
        let report = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: goal
        )
        #expect(report.items.contains { $0.kind == .bodyGoal } == false)
        #expect(report.earned.contains { $0.kind == .bodyGoal && $0.title == "78 kg" })
    }

    @Test("AC-3: recent slowdown outweighs earlier weeks and bunched logs stay open")
    func recencyWeightingAndObservationSpan() throws {
        let work = try Self.set("Squat", kg: 100)
        let slowing = [-55, -53, -51, -48, -46, -44, -41, -39, -37, -34, -32, -30, -20, -10, -5, 0].map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 30, sets: [work])
        }
        let speeding = [-55, -45, -35, -30, -25, -23, -21, -18, -16, -14, -11, -9, -7, -4, -2, 0].map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 30, sets: [work])
        }
        let slowDates = try #require(ProgressMilestones(input: .fixture(
            workouts: slowing, now: Self.now, calendar: Self.calendar
        )).items.first { $0.kind == .workouts }?.expectedDates)
        let fastDates = try #require(ProgressMilestones(input: .fixture(
            workouts: speeding, now: Self.now, calendar: Self.calendar
        )).items.first { $0.kind == .workouts }?.expectedDates)
        #expect(slowDates.lowerBound > fastDates.lowerBound && slowDates.upperBound > fastDates.upperBound)

        let bunched = [-7, -6].map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 30, sets: [work])
        }
        let bunchedReport = ProgressMilestones(input: .fixture(
            workouts: bunched, now: Self.now, calendar: Self.calendar
        ))
        #expect(bunchedReport.items.first { $0.kind == .workouts }?.expectedDates == nil)
    }

    @Test("AC-3: within-month 4-3-2-1 slowdown moves dates out and 5-week idle lift stays open")
    func withinMonthSlowdownAndIdleLift() throws {
        let work = try Self.set("Row", kg: 60)
        let slowing = [-27, -26, -25, -24, -20, -19, -18, -13, -12, 0].map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 30, sets: [work])
        }
        let speeding = [-27, -20, -19, -13, -12, -11, -5, -3, -1, 0].map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 30, sets: [work])
        }
        let slowDates = try #require(ProgressMilestones(input: .fixture(
            workouts: slowing, now: Self.now, calendar: Self.calendar
        )).items.first { $0.kind == .workouts }?.expectedDates)
        let fastDates = try #require(ProgressMilestones(input: .fixture(
            workouts: speeding, now: Self.now, calendar: Self.calendar
        )).items.first { $0.kind == .workouts }?.expectedDates)
        #expect(slowDates.lowerBound > fastDates.lowerBound && slowDates.upperBound > fastDates.upperBound)

        let idleLift = try [
            WorkoutSession(
                startedAt: Self.day(-55), durationMinutes: 30, sets: [Self.set("Bench Press", kg: 75)]
            ),
            WorkoutSession(
                startedAt: Self.day(-35), durationMinutes: 30, sets: [Self.set("Bench Press", kg: 85)]
            ),
        ]
        let idleReport = ProgressMilestones(input: .fixture(
            workouts: idleLift, now: Self.now, calendar: Self.calendar
        ))
        #expect(idleReport.items.first { $0.kind == .lift }?.expectedDates == nil)

        // Exact 1825-day upper bound (binary-exact: 18.25 / 0.0125 == 1460.0 -> 1460 * 1.25 == 1825.0)
        let exactCapGoal = try BodyGoal(
            measure: .weight, start: 88.0, startedOn: Self.day(-40), target: 69.25, pacePerWeek: 0.1
        )
        let exactCapWeights = try [Self.weighIn(88.0, offset: -40), Self.weighIn(87.5, offset: 0)]
        let exactCapReport = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: exactCapWeights),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: exactCapGoal
        )
        #expect(exactCapReport.items.first { $0.kind == .bodyGoal }?.expectedDates != nil)
    }
}
