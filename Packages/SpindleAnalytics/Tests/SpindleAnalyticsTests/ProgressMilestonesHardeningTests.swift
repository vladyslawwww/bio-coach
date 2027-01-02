import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Milestone edge hardening and regressions")
struct ProgressMilestonesHardeningTests {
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

    private static func set(_ name: String, id: String? = nil, kg: Double) throws -> ExerciseSetLog {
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

    private static func weighIn(
        _ kg: Double, offset: Int, source: DataSourceKind = .manualEntry
    ) throws -> MeasurementCheckIn {
        let id = UUID()
        let date = day(offset)
        let reading = try BodyMeasurementReading(
            checkInID: id, kind: .weight, value: kg, recordedAt: date, source: source
        )
        return MeasurementCheckIn(id: id, scheduledAt: date, readings: [reading])
    }

    @Test("Future manual reading in same check-in does not hide valid past Apple Health reading")
    func futureManualReadingDoesNotHidePastImportedReading() throws {
        let checkInID = UUID()
        let pastImported = try BodyMeasurementReading(
            checkInID: checkInID, kind: .weight, value: 82.0, recordedAt: Self.day(-1), source: .appleHealth
        )
        let futureManual = try BodyMeasurementReading(
            checkInID: checkInID,
            kind: .weight,
            value: 77.0,
            recordedAt: Self.now.addingTimeInterval(3600),
            source: .manualEntry
        )
        let checkIn = MeasurementCheckIn(
            id: checkInID, scheduledAt: Self.day(-1), readings: [pastImported, futureManual]
        )
        let goal = try BodyGoal(
            measure: .weight, start: 85.0, startedOn: Self.day(-30), target: 78.0, pacePerWeek: 0.5
        )
        let report = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: [checkIn]),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: goal
        )
        let body = try #require(report.items.first { $0.kind == .bodyGoal })
        #expect(body.current == 82.0)
    }

    @Test("Idle workouts (4+ weeks) and 4 flat weight weeks leave estimates open; gaining goal works")
    func stalledProgressLeavesEstimatesOpenAndGainWorks() throws {
        let work = try Self.set("Row", kg: 50)
        // Two workouts 35+ days ago with 5 idle weeks -> open estimate
        let idleWorkouts = [-50, -35].map {
            WorkoutSession(startedAt: Self.day($0), durationMinutes: 30, sets: [work])
        }
        // Weight dropped 85 -> 81, then 4 flat weeks at 81 -> stalled -> open estimate
        let stalledWeights = try [(-50, 85.0), (-35, 82.0), (-25, 81.0), (-14, 81.0), (0, 81.0)]
            .map { try Self.weighIn($1, offset: $0) }
        let loseGoal = try BodyGoal(
            measure: .weight, start: 85.0, startedOn: Self.day(-55), target: 78.0, pacePerWeek: 0.5
        )
        let stalled = ProgressMilestones(
            input: .fixture(
                workouts: idleWorkouts,
                measurements: MeasurementCheckInSnapshot(checkIns: stalledWeights),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: loseGoal
        )
        #expect(stalled.items.first { $0.kind == .workouts }?.expectedDates == nil)
        #expect(stalled.items.first { $0.kind == .bodyGoal }?.expectedDates == nil)

        // Gaining body goal + exact startedOn arrival boundary
        let gainGoal = try BodyGoal(
            measure: .weight, start: 70.0, startedOn: Self.day(-14), target: 75.0, pacePerWeek: 0.5
        )
        let gainWeights = try [Self.weighIn(70.0, offset: -14), Self.weighIn(72.0, offset: 0)]
        let gaining = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: gainWeights),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: gainGoal
        )
        let gainItem = try #require(gaining.items.first { $0.kind == .bodyGoal })
        #expect(gainItem.remaining == 3.0 && gainItem.expectedDates != nil)

        let exactCheckIn = try Self.weighIn(75.0, offset: -14)
        let exactStartEarned = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: [exactCheckIn]),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: gainGoal
        )
        #expect(exactStartEarned.earned.contains { $0.kind == .bodyGoal && $0.title == "75 kg" })
    }

    @Test("Pre-goal reading never leaks into in-goal average and same-minute walks count once")
    func preGoalIsolationAndMinuteBucketDedup() throws {
        // Same-day pre-goal weigh-in (1 hour before startedOn) must NOT earn a new goal
        let goal = try BodyGoal(
            measure: .weight, start: 85.0, startedOn: Self.day(0, hour: 10), target: 78.0, pacePerWeek: 0.5
        )
        let earlyID = UUID()
        let earlyReading = try BodyMeasurementReading(
            checkInID: earlyID,
            kind: .weight,
            value: 70.0,
            recordedAt: Self.day(0, hour: 9),
            source: .manualEntry
        )
        let mixed = try [
            MeasurementCheckIn(id: earlyID, scheduledAt: Self.day(0, hour: 9), readings: [earlyReading]),
            Self.weighIn(85.0, offset: 0),
        ]
        let bodyReport = ProgressMilestones(
            input: .fixture(
                measurements: MeasurementCheckInSnapshot(checkIns: mixed),
                now: Self.now,
                calendar: Self.calendar
            ),
            bodyGoal: goal
        )
        #expect(bodyReport.earned.isEmpty)
        let bodyItem = try #require(bodyReport.items.first { $0.kind == .bodyGoal })
        #expect(bodyItem.current == 85.0 && bodyItem.remaining == 7.0 && bodyItem.progress == 0)

        let baseMinute = Self.day(-7)
        let walks = try [
            ConditioningSession(
                activity: "Walk",
                startedAt: baseMinute.addingTimeInterval(10),
                durationSeconds: 1800,
                distanceMeters: 3000
            ),
            ConditioningSession(
                activity: "Walk",
                startedAt: baseMinute.addingTimeInterval(50),
                durationSeconds: 1800,
                distanceMeters: 3000
            ),
        ]
        let walkReport = ProgressMilestones(input: .fixture(
            cardio: walks, now: Self.now, calendar: Self.calendar
        ))
        #expect(walkReport.items.first { $0.kind == .distanceOnFoot }?.current == 3.0)
    }

    @Test("Catalog lift merging, all-lift awards, 4950m precision, trail ride exclusion, extreme safety")
    func liftIdentityPrecisionAndExtremeValues() throws {
        // Bench Press without ID merges with catalog ID; 3rd lift keeps its earned awards
        let workouts = try [
            WorkoutSession(startedAt: Self.day(-14), durationMinutes: 40, sets: [
                Self.set("Bench Press", id: nil, kg: 90),
                Self.set("Squat", kg: 100),
                Self.set("Overhead Press", kg: 50),
            ]),
            WorkoutSession(startedAt: Self.day(0), durationMinutes: 40, sets: [
                Self.set("Bench Press", id: "flat_bb_bench", kg: 97.5),
                Self.set("Squat", kg: 110),
            ]),
        ]
        let walks = try [
            ConditioningSession(
                activity: "Morning walk",
                startedAt: Self.day(-7),
                durationSeconds: 3000,
                distanceMeters: 4999.6
            ),
            ConditioningSession(
                activity: "Trail ride", startedAt: Self.day(-2), durationSeconds: 3600, distanceMeters: 20000
            ),
        ]
        let report = ProgressMilestones(input: .fixture(
            workouts: workouts, cardio: walks, now: Self.now, calendar: Self.calendar
        ))
        // Bench merged into a single lift track with forecast; only top 2 lifts appear in items
        #expect(report.items.filter { $0.kind == .lift }.count == 2)
        let benchTracks = report.items.filter { $0.id == "lift-flat_bb_bench" }
        #expect(benchTracks.count == 1 && benchTracks.first?.expectedDates != nil)
        // 3rd lift (Overhead Press) keeps its earned 50 kg award even though only top 2 lifts are active
        #expect(report.earned.contains { $0.kind == .lift && $0.title == "50 kg Overhead Press" })
        // 4,951 m does NOT earn 5 km and preserves positive remaining display; 9 walks summing to 5,000 m
        // earn 5 km
        let dist = try #require(report.items.first { $0.kind == .distanceOnFoot })
        #expect(dist.earned.isEmpty && dist.target == 5 && dist.remaining > 0 && dist.current < 5)
    }

    @Test("Exact integer-meter walks earn 5 km and Deadlift stays separate from Romanian Deadlift")
    func exactFiveKmAndSeparateDeadlifts() throws {
        let nineWalks = try (0 ..< 9).map { idx in
            try ConditioningSession(
                activity: "Walk",
                startedAt: Self.day(-idx - 1),
                durationSeconds: 400,
                distanceMeters: idx < 8 ? 555 : 560
            )
        }
        let exact5k = ProgressMilestones(input: .fixture(
            cardio: nineWalks, now: Self.now, calendar: Self.calendar
        ))
        #expect(exact5k.earned.contains { $0.kind == .distanceOnFoot && $0.value == 5 })

        let pulls = try [
            WorkoutSession(startedAt: Self.day(-7), durationMinutes: 40, sets: [
                Self.set("Deadlift", id: nil, kg: 150),
                Self.set("Romanian Deadlift", id: nil, kg: 70),
                Self.set("My Press", id: nil, kg: 40),
                Self.set("My Press", id: "unrelated_custom", kg: 50),
            ]),
        ]
        let pullReport = ProgressMilestones(input: .fixture(
            workouts: pulls, now: Self.now, calendar: Self.calendar
        ))
        let liftTitles = Set(pullReport.items.filter { $0.kind == .lift }.map(\.title))
        #expect(liftTitles == ["160 kg Deadlift", "80 kg Romanian Deadlift"])
        #expect(pullReport.earned.contains { $0.id == "lift-name:my press-40" })
        #expect(pullReport.earned.contains { $0.id == "lift-unrelated_custom-50" })
    }

    @Test("Extreme Int.max steps, 1e19 m walk, and 1e20 kg load do not trap or hang")
    func extremeValuesDoNotTrapOrHang() throws {
        let extremeSnap = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: Self.day(0), calendar: Self.calendar),
            day: Self.day(0),
            steps: Int.max,
            activeEnergyKcal: 100
        )
        let extremeWalk = try ConditioningSession(
            activity: "Walk", startedAt: Self.day(0), durationSeconds: 3600, distanceMeters: 1e19
        )
        let extremeLift = try WorkoutSession(
            startedAt: Self.day(0), durationMinutes: 10, sets: [Self.set("Extreme", kg: 1e20)]
        )
        let extreme = ProgressMilestones(input: .fixture(
            workouts: [extremeLift],
            days: [extremeSnap],
            cardio: [extremeWalk],
            now: Self.now,
            calendar: Self.calendar
        ))
        #expect(extreme.items.contains { $0.kind == .steps })
        #expect(extreme.items.contains { $0.kind == .distanceOnFoot })
        #expect(extreme.earned.contains { $0.kind == .steps && $0.value == 15_000_000 })
    }
}
