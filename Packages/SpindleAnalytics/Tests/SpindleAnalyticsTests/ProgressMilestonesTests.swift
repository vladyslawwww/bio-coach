import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Milestones tracking and categories")
struct ProgressMilestonesTests {
    private static let now = Date(timeIntervalSince1970: 1_775_131_200)

    private static var calendar: Calendar {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .gmt
        return cal
    }

    private static func day(_ offset: Int, hour: Int = 12) -> Date {
        let base = calendar.startOfDay(for: now)
        let shifted = calendar.date(byAdding: .day, value: offset, to: base) ?? base
        return shifted.addingTimeInterval(Double(hour) * 3600)
    }

    private static func set(_ name: String, kg: Double, warmup: Bool = false) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: name,
            loadKg: kg,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4,
            isWarmup: warmup
        )
    }

    private static func weighIn(
        _ value: Double, offset: Int, kind: BodyMeasurementKind = .weight
    ) throws -> MeasurementCheckIn {
        let id = UUID()
        let date = day(offset)
        let reading = try BodyMeasurementReading(
            checkInID: id, kind: kind, value: value, recordedAt: date, source: .manualEntry
        )
        return MeasurementCheckIn(id: id, scheduledAt: date, readings: [reading])
    }

    @Test("AC-1: counts workouts once per day, keeps earned across gaps, excludes future logs")
    func workoutDeduplicationGapsAndFuture() throws {
        let work = try Self.set("Bench Press", kg: 60)
        let warmup = try Self.set("Bench Press", kg: 20, warmup: true)
        let workouts = [
            WorkoutSession(startedAt: Self.day(-140), durationMinutes: 30, sets: [work]),
            WorkoutSession(startedAt: Self.day(-140, hour: 18), durationMinutes: 30, sets: [work]),
            WorkoutSession(startedAt: Self.day(-135), durationMinutes: 30, sets: [work]),
            WorkoutSession(startedAt: Self.day(-130), durationMinutes: 30, sets: [work]),
            WorkoutSession(startedAt: Self.day(-125), durationMinutes: 30, sets: [work]),
            WorkoutSession(startedAt: Self.day(-120), durationMinutes: 30, sets: [work]),
            WorkoutSession(startedAt: Self.day(-118), durationMinutes: 15, sets: [warmup]),
            WorkoutSession(startedAt: Self.day(2), durationMinutes: 30, sets: [work]),
            WorkoutSession(startedAt: Self.now.addingTimeInterval(3600), durationMinutes: 30, sets: [work]),
        ]
        let report = ProgressMilestones(input: HistoricalAnalytics3DEngine.Input.fixture(
            workouts: workouts, now: Self.now, calendar: Self.calendar
        ))
        let item = try #require(report.items.first { $0.kind == .workouts })
        #expect(item.current == 5)
        #expect(item.target == 10)
        #expect(item.remaining == 5)
        #expect(item.remainingText == "5 workouts to go")
        #expect(item.doneText == "5 workouts done")
        #expect(item.earned == [1, 5])
        #expect(item.expectedDates == nil)
        #expect(report.earned.contains { $0.kind == .workouts && $0.value == 5 })
    }

    @Test("AC-2: builds workouts, body goal and lift milestones with units and remaining work")
    func workoutsBodyAndLiftMilestones() throws {
        let workouts = try [
            (-42, 80.0), (-35, 82.5), (-28, 85.0), (-21, 87.5), (-14, 90.0), (-7, 92.5),
        ].map { offset, kg in
            try WorkoutSession(
                startedAt: Self.day(offset), durationMinutes: 45, sets: [Self.set("Bench Press", kg: kg)]
            )
        }
        let checkIns = try [
            (-49, 85.0), (-42, 84.5), (-35, 84.0), (-28, 83.5), (-21, 83.0), (-14, 82.5), (-7, 82.0), (
                0,
                81.5
            ),
        ].map { try Self.weighIn($1, offset: $0) }
        let goal = try BodyGoal(
            measure: .weight, start: 85.0, startedOn: Self.day(-49), target: 78.0, pacePerWeek: 0.5
        )
        let report = ProgressMilestones(
            input: HistoricalAnalytics3DEngine.Input.fixture(
                workouts: workouts,
                measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: goal
        )

        let workoutItem = try #require(report.items.first { $0.kind == .workouts })
        #expect(workoutItem.unit == .workouts)
        #expect(workoutItem.target == 10)
        #expect(workoutItem.remaining == 4)
        #expect(workoutItem.expectedDates != nil)

        let halfKg = 3.5.formatted(.number.precision(.fractionLength(0 ... 2)))
        let bodyItem = try #require(report.items.first { $0.kind == .bodyGoal })
        #expect(bodyItem.unit == .kilograms && bodyItem.title == "78 kg" && bodyItem.progress == 0.5)
        #expect(bodyItem.remainingText == "\(halfKg) kg to go")
        #expect(bodyItem.doneText == "\(halfKg) kg behind you" && bodyItem.expectedDates != nil)

        let liftRem = 7.5.formatted(.number.precision(.fractionLength(0 ... 2)))
        let liftItem = try #require(report.items.first { $0.kind == .lift })
        #expect(liftItem.unit == .kilograms && liftItem.title == "100 kg Bench Press")
        #expect(liftItem.remainingText == "\(liftRem) kg to go" && liftItem.earned.last == 90)
        #expect(liftItem.expectedDates != nil && report.next == report.items.first)
    }

    private static func walk(
        id: UUID = UUID(),
        _ activity: String,
        offset: Int,
        meters: Double
    ) throws -> ConditioningSession {
        try ConditioningSession(
            id: id, activity: activity, startedAt: day(offset), durationSeconds: 3000, distanceMeters: meters
        )
    }

    @Test("AC-2: keeps steps and on-foot distance separate and excludes non-foot cardio and duplicates")
    func walkingStepsAndDistanceMilestones() throws {
        let snapshots = (-13 ... 0).map { offset -> DailyHealthSnapshot in
            let date = Self.day(offset)
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: date, calendar: Self.calendar),
                day: date,
                steps: 6000,
                activeEnergyKcal: 350
            )
        }
        let walkID = UUID()
        let walks = try [
            Self.walk(id: walkID, "Morning walk", offset: -14, meters: 5000),
            Self.walk(id: walkID, "Morning walk", offset: -14, meters: 5000),
            Self.walk("Evening walk", offset: -7, meters: 5000),
            Self.walk("Trail run", offset: -1, meters: 4000),
            Self.walk("Cycling", offset: -2, meters: 25000),
            Self.walk("Future walk", offset: 3, meters: 10000),
        ]
        let report = ProgressMilestones(input: HistoricalAnalytics3DEngine.Input.fixture(
            days: snapshots,
            cardio: walks,
            now: Self.now,
            calendar: Self.calendar
        ))
        let stepsItem = try #require(report.items.first { $0.kind == .steps })
        #expect(stepsItem.unit == .steps)
        #expect(stepsItem.current == 84000)
        #expect(stepsItem.target == 100_000)
        #expect(stepsItem.remainingText == "\(16000.formatted()) steps to go")
        #expect(stepsItem.expectedDates != nil)

        let distItem = try #require(report.items.first { $0.kind == .distanceOnFoot })
        #expect(distItem.unit == .kilometers)
        #expect(distItem.current == 14)
        #expect(distItem.target == 25)
        #expect(distItem.remainingText == "11 km to go")
        #expect(distItem.expectedDates != nil)
    }

    @Test("AC-2: reached body goal moves into earned milestones and waist uses cm")
    func reachedBodyGoalAndWaistUnit() throws {
        let checkIns = try [
            Self.weighIn(84, offset: -14, kind: .waist),
            Self.weighIn(80, offset: 0, kind: .waist),
        ]
        let goal = try BodyGoal(
            measure: .waist, start: 86, startedOn: Self.day(-30), target: 80, pacePerWeek: 0.5
        )
        let report = ProgressMilestones(
            input: HistoricalAnalytics3DEngine.Input.fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: goal
        )
        #expect(report.items.contains { $0.kind == .bodyGoal } == false)
        let earned = try #require(report.earned.first { $0.kind == .bodyGoal })
        #expect(earned.title == "80 cm")
        #expect(earned.unit == .centimeters)
    }

    @Test("Empty input yields no milestones and zero training days")
    func emptyInput() {
        let report = ProgressMilestones(input: HistoricalAnalytics3DEngine.Input.fixture(
            now: Self.now, calendar: Self.calendar
        ))
        #expect(report.items.isEmpty)
        #expect(report.earned.isEmpty)
        #expect(report.next == nil)
        #expect(report.trainingDaysThisWeek == 0)
    }

    @Test("Zero step and walk days do not dilute pace")
    func zeroDaysIgnoredInPace() throws {
        let snaps = [(-40, 0), (-7, 3000), (-3, 3000), (0, 2000)].map { offset, steps in
            let date = Self.day(offset)
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: date, calendar: Self.calendar),
                day: date,
                steps: steps,
                activeEnergyKcal: steps > 0 ? 200 : 0,
                hasMeasuredSteps: true
            )
        }
        let walks = try [
            Self.walk("Walk", offset: -40, meters: 0),
            Self.walk("Walk", offset: -7, meters: 2000),
            Self.walk("Walk", offset: 0, meters: 2000),
        ]
        let report = ProgressMilestones(input: .fixture(
            days: snaps, cardio: walks, now: Self.now, calendar: Self.calendar
        ))
        let today = Self.calendar.startOfDay(for: Self.now)
        let stepDates = try #require(report.items.first { $0.kind == .steps }?.expectedDates)
        let walkDates = try #require(report.items.first { $0.kind == .distanceOnFoot }?.expectedDates)
        #expect(Self.calendar.dateComponents([.day], from: today, to: stepDates.lowerBound).day == 1)
        #expect(Self.calendar.dateComponents([.day], from: today, to: walkDates.lowerBound).day == 2)
    }
}
