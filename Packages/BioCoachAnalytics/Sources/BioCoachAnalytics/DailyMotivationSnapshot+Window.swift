import BioCoachDomain
import Foundation

extension DailyMotivationSnapshot {
    static func recentWindow(
        _ sorted: [DailyHealthSnapshot],
        days: Int,
        through referenceDate: Date,
        calendar: Calendar
    ) -> [DailyHealthSnapshot] {
        let end = calendar.startOfDay(for: referenceDate)
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: end) else {
            return sorted
        }
        return sorted.filter {
            let day = calendar.startOfDay(for: $0.day)
            return day >= start && day <= end
        }
    }

    static func mergeWorkouts(
        _ workouts: [WorkoutSession],
        into snapshots: [DailyHealthSnapshot],
        through referenceDate: Date,
        calendar: Calendar
    ) -> [DailyHealthSnapshot] {
        let end = calendar.startOfDay(for: referenceDate)
        let start = calendar.date(byAdding: .day, value: -6, to: end) ?? end
        let inWindow = workouts.filter { session in
            guard !session.sets.isEmpty else { return false }
            let day = calendar.startOfDay(for: session.startedAt)
            return day >= start && day <= end
        }
        let grouped = Dictionary(grouping: inWindow) {
            DailyHealthSnapshot.dayIdentifier(for: $0.startedAt, calendar: calendar)
        }
        var byDay = Dictionary(uniqueKeysWithValues: snapshots.map { ($0.id, $0) })
        for (dayID, sessions) in grouped {
            if let snap = byDay[dayID] {
                byDay[dayID] = mergedSnapshot(snap, adding: sessions)
            } else if let first = sessions.first {
                byDay[dayID] = DailyHealthSnapshot(
                    id: dayID,
                    day: calendar.startOfDay(for: first.startedAt),
                    steps: 0,
                    activeEnergyKcal: 0,
                    workouts: deduplicateSessions(sessions),
                    hasMeasuredSteps: false,
                    hasMeasuredActiveEnergy: false
                )
            }
        }
        return byDay.values.sorted { $0.day < $1.day }
    }

    static func hydrationBottleCount(
        wellness: WellnessRoutineSnapshot,
        on date: Date,
        calendar: Calendar
    ) -> Double {
        let effectiveML = wellness.waterLogs
            .filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }
            .reduce(0) { $0 + $1.effectiveHydrationMillilitres }
        let bottle = max(
            1,
            wellness.waterRoutine?.bottleAmountMillilitres ?? WaterRoutine.defaultBottleMillilitres
        )
        return Double(effectiveML) / Double(bottle)
    }

    private static func mergedSnapshot(
        _ snap: DailyHealthSnapshot,
        adding sessions: [WorkoutSession]
    ) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: snap.id,
            day: snap.day,
            steps: snap.steps,
            activeEnergyKcal: snap.activeEnergyKcal,
            sleep: snap.sleep,
            nutrition: snap.nutrition,
            mood: snap.mood,
            workouts: deduplicateSessions(snap.workouts + sessions),
            importedActivities: snap.importedActivities,
            heart: snap.heart,
            hasMeasuredSteps: snap.hasMeasuredSteps,
            hasMeasuredActiveEnergy: snap.hasMeasuredActiveEnergy
        )
    }

    private static func deduplicateSessions(_ sessions: [WorkoutSession]) -> [WorkoutSession] {
        var seen: Set<UUID> = []
        return sessions.filter { seen.insert($0.id).inserted }
    }
}
