#if DEBUG
    import Foundation
    import SpindleDomain
    import SpindleSync

    /// A made-up day for screenshots, started with `--spindle-scenario watchDrink` or `watchCovered`.
    enum WatchDemoDay: String {
        case watchDrink, watchCovered

        static var current: Self? {
            let arguments = ProcessInfo.processInfo.arguments
            guard
                let flag = arguments.firstIndex(of: "--spindle-scenario"),
                arguments.indices.contains(flag + 1)
            else { return nil }
            return Self(rawValue: arguments[flag + 1])
        }

        func handoff(now: Date) -> WatchHandoff {
            let isCovered = self == .watchCovered
            let day = TodayGlance(
                dayID: DailyHealthSnapshot.dayIdentifier(for: now, calendar: .current),
                isPaused: false,
                steps: isCovered ? [] : [
                    .init(
                        id: "water",
                        title: "Water",
                        detail: "",
                        kind: .hydrationTarget,
                        slot: .daytime,
                        finishesWithTap: true
                    ),
                ],
                goals: [
                    .init(
                        pillar: .food,
                        progress: isCovered ? 1 : 0.6,
                        reading: isCovered ? "175 of 170 g protein" : "102 of 170 g protein"
                    ),
                    .init(pillar: .movement, progress: 1, reading: "9,420 steps"),
                    .init(pillar: .strength, progress: 1, reading: "3 working sets"),
                    .init(pillar: .mind, progress: 1, reading: "Mood 4, energy 4 of 5"),
                    .init(pillar: .sleep, progress: 1, reading: "7.6 h sleep"),
                ],
                water: .init(loggedMillilitres: isCovered ? 1500 : 750, routine: .standard),
                slotStarts: [.init(slot: .daytime, date: Calendar.current.startOfDay(for: now))]
            )
            return WatchHandoff(
                days: [day], recentExercises: [], restSeconds: 90, confirmed: [], sentAt: now
            )
        }
    }
#endif
