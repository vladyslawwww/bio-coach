import BioCoachDomain
import Foundation

struct PillarProtectionContext {
    let day: Date
    let isToday: Bool
    let isPaused: Bool
    let index: PillarCalendarDataIndex
    let thresholds: PillarGoalThresholds
}

struct PillarCalendarDataIndex {
    let calendar: Calendar
    let snapshotsByDayID: [String: DailyHealthSnapshot]
    let workingSetsByDayID: [String: Int]
    let waterMlByDayID: [String: Int]
    let waterGoalMl: Int
    let supplementDays: Set<String>
    let bodyDays: Set<String>
    let weeklyTrainingCounts: [Date: Int]
    let routinePause: RoutinePause?

    init(input: HistoricalAnalytics3DEngine.Input) {
        let cal = input.calendar
        calendar = cal
        snapshotsByDayID = Dictionary(
            input.healthSnapshots.map { ($0.id, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        let todayID = DailyHealthSnapshot.dayIdentifier(for: input.referenceDate, calendar: cal)
        let activeWorkouts = Self.activeWorkouts(from: input.workouts, todayID: todayID, calendar: cal)
        workingSetsByDayID = activeWorkouts.reduce(into: [:]) {
            $0[$1.dayID, default: 0] += $1.workingSets
        }
        let trainedDays = Set(activeWorkouts.map(\.dayStart))
        weeklyTrainingCounts = trainedDays.compactMap {
            cal.dateInterval(of: .weekOfYear, for: $0)?.start
        }.reduce(into: [:]) { $0[$1, default: 0] += 1 }
        waterMlByDayID = input.wellnessSnapshot.waterLogs.reduce(into: [:]) { counts, log in
            let dayID = DailyHealthSnapshot.dayIdentifier(for: log.loggedAt, calendar: cal)
            counts[dayID, default: 0] += log.effectiveHydrationMillilitres
        }
        waterGoalMl = max(
            1,
            input.wellnessSnapshot.waterRoutine?.dailyGoalMillilitres
                ?? WaterRoutine.defaultDailyGoalMillilitres
        )
        supplementDays = Set(input.wellnessSnapshot.supplementLogs.map {
            DailyHealthSnapshot.dayIdentifier(for: $0.loggedAt, calendar: cal)
        })
        bodyDays = Set(input.measurements.checkIns.filter {
            !$0.readings.isEmpty || !$0.progressPhotoIDs.isEmpty
        }.map { DailyHealthSnapshot.dayIdentifier(for: $0.scheduledAt, calendar: cal) })
        routinePause = input.wellnessSnapshot.routinePause
    }

    func hydrationRatio(for dayID: String) -> Double {
        Double(waterMlByDayID[dayID, default: 0]) / Double(waterGoalMl)
    }

    func weeklyTrainingDays(containing day: Date) -> Int {
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: day)?.start else { return 0 }
        return weeklyTrainingCounts[weekStart, default: 0]
    }

    func isPaused(on day: Date) -> Bool {
        guard let pause = routinePause else { return false }
        let start = calendar.startOfDay(for: pause.startDate)
        let end = calendar.startOfDay(for: pause.endDate)
        return day >= start && day <= end
    }

    private struct ActiveWorkoutDay {
        let dayID: String
        let dayStart: Date
        let workingSets: Int
    }

    private static func activeWorkouts(
        from workouts: [WorkoutSession],
        todayID: String,
        calendar: Calendar
    ) -> [ActiveWorkoutDay] {
        workouts.compactMap { workout -> ActiveWorkoutDay? in
            let working = workout.sets.count { !$0.isWarmup }
            guard working > 0 else { return nil }
            let dayID = DailyHealthSnapshot.dayIdentifier(for: workout.startedAt, calendar: calendar)
            guard dayID <= todayID else { return nil }
            return ActiveWorkoutDay(
                dayID: dayID,
                dayStart: calendar.startOfDay(for: workout.startedAt),
                workingSets: working
            )
        }
    }
}
