import Foundation
import SpindleDomain
import SpindleVision

extension AppLaunchScenario {
    /// A slow loss over eight weeks, with the last weigh-in yesterday.
    var initialMeasurements: MeasurementCheckInSnapshot {
        guard
            self == .todayPopulated || self == .todaySuggestions || self == .todayMilestones || self ==
            .todayRecaps
        else { return MeasurementCheckInSnapshot() }
        let weights = [84.1, 84.0, 83.9, 83.6, 83.3, 83.1, 82.8, 82.4].enumerated()
        var readings = weights
            .map { index, value in (BodyMeasurementKind.weight, value, 7 * (7 - index) + 1) }
        readings += [(.height, 181, 50), (.waist, 88, 8)]
        do {
            return try MeasurementCheckInSnapshot(checkIns: readings.map { kind, value, daysAgo in
                let id = UUID()
                let date = Self.fixtureDate.addingTimeInterval(-Double(daysAgo) * 86400)
                return try MeasurementCheckIn(id: id, scheduledAt: date, readings: [BodyMeasurementReading(
                    checkInID: id, kind: kind, value: value, recordedAt: date, source: .manualEntry
                )])
            })
        } catch {
            return MeasurementCheckInSnapshot()
        }
    }

    /// Four weeks of check-ins on most days, with fewer steps than the goal.
    static var habitSnapshots: [DailyHealthSnapshot] {
        (1 ... 28).filter { $0 % 7 != 0 }.map { daysAgo in
            let day = fixtureDayStart.addingTimeInterval(-Double(daysAgo) * 86400)
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: fixtureCalendar),
                day: day,
                steps: 4200 + daysAgo % 5 * 200,
                activeEnergyKcal: 300,
                sleep: SleepRecord(durationHours: 7.2, bedtimeHour24: 23),
                mood: MoodCheckIn(moodScore: 4, energyScore: 3, stressScore: 2)
            )
        }
    }

    static var populatedSnapshots: [DailyHealthSnapshot] {
        let cal = fixtureCalendar
        let offsets = [0, -1, -2, -4, -5, -7]
        return offsets.compactMap { offset -> DailyHealthSnapshot? in
            guard let day = cal.date(byAdding: .day, value: offset, to: fixtureDayStart) else {
                return nil
            }
            let dayID = DailyHealthSnapshot.dayIdentifier(for: day, calendar: cal)
            let isFullDay = offset == 0 || offset == -1 || offset == -4
            return DailyHealthSnapshot(
                id: dayID,
                day: day,
                steps: isFullDay ? 9420 : 6200,
                activeEnergyKcal: isFullDay ? 540 : 340,
                sleep: SleepRecord(durationHours: isFullDay ? 7.6 : 6.7, bedtimeHour24: 22.8),
                nutrition: DailyNutrition(
                    caloriesKcal: 2350,
                    proteinGrams: isFullDay ? 175 : 135,
                    carbsGrams: 240,
                    fatGrams: 72,
                    targetCaloriesKcal: 2400,
                    targetProteinGrams: 170,
                    source: .fitatuViaHealthKit
                ),
                mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2),
                workouts: offset == 0 ? Self.fixtureWorkouts : []
            )
        }
    }

    static let fixtureGyms = GymSettings(
        venues: [TrainingVenueProfile(id: "fixture-gym", name: "Fixture Gym")],
        defaultVenueID: "fixture-gym"
    )

    /// The simulator has no camera. In a scenario the first label has no readable text, the next ones do.
    static func fixtureLabel(afterScans count: Int) -> LabelScan? {
        guard current() != nil else { return nil }
        return LabelScan(rows: count == 0 ? [] : [.init(text: "TECHNOGYM"), .init(text: "Seated Calf Raise")])
    }

    /// Sixty days on which energy follows sleep, enough to still hold in the scan of two weeks ago.
    static var patternSnapshots: [DailyHealthSnapshot] {
        let sleepTenths = [
            81, 64, 77, 70, 62, 84, 66, 73, 79, 60, 68, 82, 75, 63, 71, 86, 65, 78, 61, 74,
            69, 83, 67, 76, 62, 80, 72, 64, 85, 70, 66, 79, 63, 77, 74, 61, 82, 68, 73, 65,
        ]
        return (sleepTenths + sleepTenths.prefix(20)).enumerated().compactMap { index, tenths in
            guard
                let day = fixtureCalendar.date(byAdding: .day, value: index - 60, to: fixtureDayStart)
            else { return nil }
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: fixtureCalendar),
                day: day,
                steps: 0,
                activeEnergyKcal: 0,
                sleep: SleepRecord(
                    durationHours: Double(tenths) / 10, bedtimeHour24: 23, attributedToWakeDay: true
                ),
                mood: MoodCheckIn(
                    moodScore: 4, energyScore: (tenths - 45 + index % 3 * 4) / 10 + 1, stressScore: 2
                )
            )
        }
    }

    static var fixtureWorkouts: [WorkoutSession] {
        do {
            let set1 = try ExerciseSetLog(
                exerciseName: "Incline Dumbbell Press",
                exerciseID: "incline_db_press",
                loadKg: 30,
                reps: 10,
                rir: 2,
                mindMuscleConnection: 4,
                perceivedTension: 4,
                muscleGroup: .chest
            )
            let set2 = try ExerciseSetLog(
                exerciseName: "Lat Pulldown",
                exerciseID: "lat_pulldown",
                loadKg: 65,
                reps: 10,
                rir: 2,
                mindMuscleConnection: 4,
                perceivedTension: 4,
                muscleGroup: ExerciseCatalog.match(name: "Lat Pulldown")?.primaryMuscle
            )
            return [WorkoutSession(startedAt: Date(), durationMinutes: 35, sets: [set1, set2])]
        } catch {
            return []
        }
    }

    static var todayFixtureWorkouts: [WorkoutSession] {
        do {
            let sets = try (0 ..< 3).map { _ in
                try ExerciseSetLog(
                    exerciseName: "Incline Dumbbell Press",
                    exerciseID: "incline_db_press",
                    loadKg: 30,
                    reps: 10,
                    rir: 2,
                    mindMuscleConnection: 4,
                    perceivedTension: 4,
                    muscleGroup: .chest
                )
            }
            let cal = fixtureCalendar
            return [0, -1, -4].compactMap { offset -> WorkoutSession? in
                guard let day = cal.date(byAdding: .day, value: offset, to: fixtureDate) else { return nil }
                return WorkoutSession(startedAt: day, durationMinutes: 35, sets: sets)
            }
        } catch {
            return []
        }
    }

    var initialBodyGoal: BodyGoal? {
        guard self == .todayMilestones || self == .todayRecaps else { return nil }
        do {
            return try BodyGoal(
                measure: .weight,
                start: 84.1,
                startedOn: Self.fixtureDate.addingTimeInterval(-50 * 86400),
                target: 78.0,
                pacePerWeek: 0.5
            )
        } catch {
            return nil
        }
    }

    var initialCardio: [ConditioningSession] {
        guard self == .todayMilestones || self == .todayRecaps else { return [] }
        let offsets = [42, 35, 28, 21, 14, 7, 2]
        return offsets.compactMap { daysAgo in
            let date = Self.fixtureDate.addingTimeInterval(-Double(daysAgo) * 86400)
            do {
                return try ConditioningSession(
                    activity: "Morning walk",
                    startedAt: date,
                    durationSeconds: 3100,
                    distanceMeters: 5200
                )
            } catch {
                return nil
            }
        }
    }

    static var milestoneSnapshots: [DailyHealthSnapshot] {
        (0 ..< 28).map { daysAgo in
            let day = fixtureDayStart.addingTimeInterval(-Double(daysAgo) * 86400)
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: fixtureCalendar),
                day: day,
                steps: 6800 + (daysAgo % 4) * 550,
                activeEnergyKcal: 420
            )
        }
    }

    static var recapSnapshots: [DailyHealthSnapshot] {
        (0 ..< 45).map { daysAgo in
            let day = fixtureDayStart.addingTimeInterval(-Double(daysAgo) * 86400)
            let isStrongDay = daysAgo % 3 != 0
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: fixtureCalendar),
                day: day,
                steps: isStrongDay ? 8600 : 5400,
                activeEnergyKcal: isStrongDay ? 480 : 320,
                sleep: SleepRecord(
                    durationHours: isStrongDay ? 7.7 : 6.5,
                    bedtimeHour24: isStrongDay ? 22.7 : 23.6
                ),
                nutrition: DailyNutrition(
                    caloriesKcal: 2300,
                    proteinGrams: isStrongDay ? 172 : 140,
                    carbsGrams: 235,
                    fatGrams: 70,
                    targetCaloriesKcal: 2400,
                    targetProteinGrams: 165,
                    source: .fitatuViaHealthKit
                ),
                mood: MoodCheckIn(
                    moodScore: isStrongDay ? 4 : 3,
                    energyScore: isStrongDay ? 4 : 3,
                    stressScore: 2
                )
            )
        }
    }

    static var milestoneFixtureWorkouts: [WorkoutSession] {
        let entries: [(daysAgo: Int, benchKg: Double)] = [
            (49, 82.5), (46, 82.5), (42, 85), (39, 85), (35, 85),
            (31, 87.5), (27, 87.5), (23, 87.5), (19, 90), (15, 90),
            (11, 90), (7, 92.5), (3, 92.5),
        ]
        return entries.compactMap { entry in
            do {
                let sets = try (0 ..< 3).map { _ in
                    try ExerciseSetLog(
                        exerciseName: "Bench Press",
                        exerciseID: "bench_press",
                        loadKg: entry.benchKg,
                        reps: 5,
                        rir: 2,
                        mindMuscleConnection: 4,
                        perceivedTension: 4,
                        muscleGroup: .chest
                    )
                }
                let date = fixtureDate.addingTimeInterval(-Double(entry.daysAgo) * 86400)
                return WorkoutSession(startedAt: date, durationMinutes: 45, sets: sets)
            } catch {
                return nil
            }
        }
    }
}
