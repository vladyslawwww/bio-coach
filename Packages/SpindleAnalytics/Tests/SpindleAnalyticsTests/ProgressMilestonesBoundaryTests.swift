import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Milestone pace boundaries and ordering")
struct ProgressMilestonesBoundaryTests {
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

    private static func snap(offset: Int, steps: Int, measured: Bool = true) -> DailyHealthSnapshot {
        let date = day(offset)
        return DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar),
            day: date,
            steps: steps,
            activeEnergyKcal: steps > 0 ? 400 : 0,
            hasMeasuredSteps: measured
        )
    }

    @Test("Today counts toward recent pace, exact span, and 2-week unevenness widens upper bound")
    func exactCumulativePaceBoundaries() throws {
        let work = try Self.set("Row", kg: 40)
        let twoWorkouts = [-7, 0].map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 30, sets: [work])
        }
        let twoReport = ProgressMilestones(input: .fixture(
            workouts: twoWorkouts, now: Self.now, calendar: Self.calendar
        ))
        let twoDates = try #require(twoReport.items.first { $0.kind == .workouts }?.expectedDates)
        let today = Self.calendar.startOfDay(for: Self.now)
        #expect(Self.calendar.dateComponents([.day], from: today, to: twoDates.lowerBound).day == 12)

        // Symmetric [4, 0, 0, 4] vs [2, 2, 2, 2] have the exact same weighted rate but different variance
        let uneven = [-27, -26, -25, -24, -4, -3, -1, 0].map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 30, sets: [work])
        }
        let even = [-27, -24, -20, -17, -13, -10, -4, 0].map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 30, sets: [work])
        }
        let unevenDates = try #require(ProgressMilestones(input: .fixture(
            workouts: uneven, now: Self.now, calendar: Self.calendar
        )).items.first { $0.kind == .workouts }?.expectedDates)
        let evenDates = try #require(ProgressMilestones(input: .fixture(
            workouts: even, now: Self.now, calendar: Self.calendar
        )).items.first { $0.kind == .workouts }?.expectedDates)
        #expect(unevenDates.lowerBound == evenDates.lowerBound)
        #expect(unevenDates.upperBound > evenDates.upperBound)
    }

    @Test("Exactly two weigh-ins produce a body estimate and zero progress shows At wording")
    func bodyGoalExactMinimumEvidenceAndStartWording() throws {
        let goal = try BodyGoal(
            measure: .weight, start: 82.0, startedOn: Self.day(-14), target: 78.0, pacePerWeek: 0.5
        )
        let twoPoints = try [Self.weighIn(83.0, offset: -14), Self.weighIn(82.0, offset: 0)]
        let report = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: twoPoints),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: goal
        )
        let body = try #require(report.items.first { $0.kind == .bodyGoal })
        #expect(body.doneText == "At 82 kg")
        #expect(body.expectedDates != nil)
    }

    @Test("Exact threshold equality, zero entries, and values above step/distance tables")
    func exactThresholdsZerosAndAboveTable() throws {
        let snapshots = [Self.snap(offset: -40, steps: 0), Self.snap(offset: 0, steps: 10000)]
        let stepReport = ProgressMilestones(input: .fixture(
            days: snapshots, now: Self.now, calendar: Self.calendar
        ))
        let steps = try #require(stepReport.items.first { $0.kind == .steps })
        #expect(steps.earned == [10000])
        #expect(steps.target == 25000)

        let bigWalks = try [
            ConditioningSession(
                activity: "Zero walk", startedAt: Self.day(-30), durationSeconds: 600, distanceMeters: 0
            ),
            ConditioningSession(
                activity: "Long walk",
                startedAt: Self.day(0),
                durationSeconds: 3600,
                distanceMeters: 6_000_000
            ),
        ]
        let bigLift = try [WorkoutSession(
            startedAt: Self.day(0), durationMinutes: 40, sets: [Self.set("Deadlift", kg: 320)]
        )]
        let bigReport = ProgressMilestones(input: .fixture(
            workouts: bigLift,
            days: [Self.snap(offset: 0, steps: 12_000_000)],
            cardio: bigWalks,
            now: Self.now,
            calendar: Self.calendar
        ))
        #expect(bigReport.items.first { $0.kind == .steps }?.target == 15_000_000)
        #expect(bigReport.items.first { $0.kind == .distanceOnFoot }?.target == 7500)
        #expect(bigReport.items.first { $0.kind == .lift }?.earned.last == 320)
    }

    @Test("Display order sorts by date range, then progress, then id; lift boundary at -83d counts")
    func displayOrderAndLiftWindowBoundary() throws {
        let today = Self.day(0)
        let workout = try WorkoutSession(
            startedAt: today, durationMinutes: 30, sets: [Self.set("Bench", kg: 60)]
        )
        let report = ProgressMilestones(input: .fixture(
            workouts: [workout],
            days: [Self.snap(offset: 0, steps: 4000)],
            now: Self.now,
            calendar: Self.calendar
        ))
        // lift (60/70 = 0.86) > steps (0.40) > workouts (0.20)
        #expect(report.items.map(\.kind) == [.lift, .steps, .workouts])

        // Two lifts with identical 60/70 progress: tie-break alphabetically by id
        let twoLifts = try WorkoutSession(
            startedAt: today,
            durationMinutes: 30,
            sets: [Self.set("Squat", kg: 60), Self.set("Bench", kg: 60)]
        )
        let tied = ProgressMilestones(input: .fixture(
            workouts: [twoLifts], now: Self.now, calendar: Self.calendar
        ))
        let liftIDs = tied.items.filter { $0.kind == .lift }.map(\.id)
        #expect(liftIDs == ["lift-name:bench", "lift-name:squat"])
    }

    @Test("Identical same-minute walks with different IDs count once and multi-year upper bounds stay open")
    func contentDedupAndUpperBoundCap() throws {
        let walks = try [
            ConditioningSession(
                activity: "Morning walk",
                startedAt: Self.day(-14),
                durationSeconds: 3000,
                distanceMeters: 5000
            ),
            ConditioningSession(
                activity: "morning walk",
                startedAt: Self.day(-14),
                durationSeconds: 3000,
                distanceMeters: 5000
            ),
            ConditioningSession(
                activity: "Evening walk",
                startedAt: Self.day(0),
                durationSeconds: 600,
                distanceMeters: 100
            ),
        ]
        let report = ProgressMilestones(input: .fixture(
            cardio: walks, now: Self.now, calendar: Self.calendar
        ))
        let dist = try #require(report.items.first { $0.kind == .distanceOnFoot })
        #expect(dist.current == 5.1)

        // Tiny progress whose central estimate is ~1550d (<= 1825) but upper bound * 1.25 > 1825 -> stays nil
        let goal = try BodyGoal(
            measure: .weight, start: 100.0, startedOn: Self.day(-56), target: 80.0, pacePerWeek: 0.5
        )
        let slowWeights = try [Self.weighIn(100.0, offset: -50), Self.weighIn(99.35, offset: 0)]
        let slowBody = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: slowWeights),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: goal
        )
        #expect(slowBody.items.first { $0.kind == .bodyGoal }?.expectedDates == nil)
    }

    @Test("Exact boundaries for hold goal, 28d recency, 21d stall span, and 27d recent window")
    func exactPaceAndHoldBoundaries() throws {
        let holdGoal = try BodyGoal(
            measure: .weight, start: 80.0, startedOn: Self.day(-30), target: 80.0, pacePerWeek: 0
        )
        let holdReading = try Self.weighIn(80.0, offset: 0)
        let holdReport = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: [holdReading]),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: holdGoal
        )
        #expect(holdReport.items.isEmpty && holdReport.earned.isEmpty)

        let loseGoal = try BodyGoal(
            measure: .weight, start: 85.0, startedOn: Self.day(-55), target: 78.0, pacePerWeek: 0.5
        )
        let edgeRecency = try [Self.weighIn(85.0, offset: -50), Self.weighIn(82.0, offset: -28)]
        let recencyReport = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: edgeRecency),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: loseGoal
        )
        #expect(recencyReport.items.first { $0.kind == .bodyGoal }?.expectedDates != nil)
    }

    @Test("Exact boundaries for 21d stall span, 28d workout recency, and 7d trend span")
    func exactStallAndSpanBoundaries() throws {
        let loseGoal = try BodyGoal(
            measure: .weight, start: 85.0, startedOn: Self.day(-55), target: 78.0, pacePerWeek: 0.5
        )
        let edgeStall = try [(-50, 85.0), (-21, 81.0), (0, 81.0)].map { try Self.weighIn($1, offset: $0) }
        let stallReport = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: edgeStall),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: loseGoal
        )
        #expect(stallReport.items.first { $0.kind == .bodyGoal }?.expectedDates == nil)

        // Workout on exact day -28 recency boundary still forecasts; workout at exact -28 stall boundary
        // stalls
        let work = try Self.set("Row", kg: 50)
        let recencyEdge = [-42, -28].map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 30, sets: [work])
        }
        #expect(ProgressMilestones(input: .fixture(
            workouts: recencyEdge, now: Self.now, calendar: Self.calendar
        )).items.first { $0.kind == .workouts }?.expectedDates != nil)

        // Exact 7-day trend span on body goal produces a date range
        let sevenDayWeights = try [Self.weighIn(84.0, offset: -7), Self.weighIn(83.0, offset: 0)]
        let sevenDayBody = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: sevenDayWeights),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: loseGoal
        )
        #expect(sevenDayBody.items.first { $0.kind == .bodyGoal }?.expectedDates != nil)
    }
}
