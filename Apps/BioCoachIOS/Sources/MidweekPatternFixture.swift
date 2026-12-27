import BioCoachDomain
import Foundation

enum MidweekPatternFixture {
    static var snapshots: [DailyHealthSnapshot] {
        let calendar = AppLaunchScenario.fixtureCalendar
        guard let firstDay = calendar.date(byAdding: .day, value: -15, to: AppLaunchScenario.fixtureDayStart)
        else {
            return []
        }
        return (0 ..< 16).compactMap { index in
            guard let day = calendar.date(byAdding: .day, value: index, to: firstDay) else {
                return nil
            }
            let lateBedtime = index.isMultiple(of: 2)
            let stress = lateBedtime ? 5 : 2
            let didTrain = !((index > 0) && ((index - 1).isMultiple(of: 2)))
            let workouts = didTrain
                ? [WorkoutSession(
                    id: UUID(uuid: (71, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(index))),
                    startedAt: day + 3600,
                    durationMinutes: 30,
                    sets: []
                )]
                : []
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar),
                day: day,
                steps: 0,
                activeEnergyKcal: 0,
                sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: lateBedtime ? 24.0 : 22.0),
                mood: MoodCheckIn(moodScore: 4, energyScore: 3, stressScore: stress),
                workouts: workouts
            )
        }
    }
}
