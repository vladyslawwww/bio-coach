import Foundation
import SpindleDomain

extension AppLaunchScenario {
    /// A slow loss over eight weeks, with the last weigh-in yesterday.
    var initialMeasurements: MeasurementCheckInSnapshot {
        guard self == .todayPopulated || self == .todaySuggestions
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

    /// Forty days on which energy follows sleep.
    static var patternSnapshots: [DailyHealthSnapshot] {
        let sleepTenths = [
            81, 64, 77, 70, 62, 84, 66, 73, 79, 60, 68, 82, 75, 63, 71, 86, 65, 78, 61, 74,
            69, 83, 67, 76, 62, 80, 72, 64, 85, 70, 66, 79, 63, 77, 74, 61, 82, 68, 73, 65,
        ]
        return sleepTenths.enumerated().compactMap { index, tenths in
            guard
                let day = fixtureCalendar.date(byAdding: .day, value: index - 40, to: fixtureDayStart)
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
}
