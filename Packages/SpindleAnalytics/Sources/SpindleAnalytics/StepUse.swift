import Foundation
import SpindleDomain

/// Which steps were really done on each of the last four weeks' days, without today and paused days.
struct StepUse {
    static let days = 28

    /// The part of the day a step is mostly done in.
    struct Habit {
        let slot: RoutineSlot
        let days: Int
        let of: Int
    }

    /// Days on which someone logged or ticked anything. A scale that reports by itself is not use.
    let usedDays: Int
    private let doneDays: [RoutineItemKind: Set<String>]
    /// The first time on each day, where the logs know it.
    private let times: [RoutineItemKind: [Date]]

    init(archive: DailyRoutineArchive, input: HistoricalAnalytics3DEngine.Input) {
        let calendar = input.calendar
        func id(_ date: Date) -> String {
            DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar)
        }
        let window = Set((1 ... Self.days).compactMap { offset -> String? in
            guard
                let date = calendar.date(byAdding: .day, value: -offset, to: input.referenceDate),
                input.wellnessSnapshot.pause(on: date, calendar: calendar) == nil
            else { return nil }
            return id(date)
        })
        let overrides = archive.dayOverrides.values.filter { window.contains($0.dayID) && !$0.isEmpty }
        var doneDays: [RoutineItemKind: Set<String>] = [:]
        var times: [RoutineItemKind: [Date]] = [:]
        for kind in RoutineItemKind.allCases {
            let byDay = Dictionary(
                grouping: Self.logged(kind, input: input, goals: archive.config.pillarThresholds), by: id
            ).filter { window.contains($0.key) }
            let itemID = archive.config.item(kind: kind)?.id ?? kind.rawValue
            let ticked = overrides.filter { $0.completedItemIDs.contains(itemID) }.map(\.dayID)
            doneDays[kind] = Set(byDay.keys).union(ticked)
            times[kind] = kind.hasLoggedTime ? byDay.values.compactMap { $0.min() } : []
        }
        let ownWeighIns = input.measurements.checkIns
            .filter { $0.readings.contains { $0.source == .manualEntry } }
            .map { id($0.scheduledAt) }
        let used = doneDays.filter { $0.key != .weighIn && $0.key != .bodyMeasurements }.values
            .reduce(Set(overrides.map(\.dayID)).union(ownWeighIns)) { $0.union($1) }
            .intersection(window)
        self.doneDays = doneDays.mapValues { $0.intersection(used) }
        self.times = times
        usedDays = used.count
    }

    /// Any drink counts here, because the question is whether water is logged and not whether it was enough.
    private static func logged(
        _ kind: RoutineItemKind, input: HistoricalAnalytics3DEngine.Input, goals: PillarGoalThresholds
    ) -> [Date] {
        kind == .hydrationTarget
            ? input.wellnessSnapshot.waterLogs.map(\.loggedAt)
            : DailyRoutineEvaluator.doneDates(for: kind, input: input, thresholds: goals)
    }

    func done(_ kind: RoutineItemKind) -> Int {
        doneDays[kind]?.count ?? 0
    }

    func share(_ kind: RoutineItemKind) -> Double {
        usedDays == 0 ? 0 : Double(done(kind)) / Double(usedDays)
    }

    func usualSlot(
        _ kind: RoutineItemKind, config: DailyRoutineConfig, calendar: Calendar
    ) -> Habit? {
        let slots = (times[kind] ?? []).map { config.activeSlot(at: $0, calendar: calendar) }
        let counts = Dictionary(grouping: slots, by: \.self).mapValues(\.count)
        return counts.max { $0.value < $1.value }.map {
            Habit(slot: $0.key, days: $0.value, of: slots.count)
        }
    }
}

private extension RoutineItemKind {
    /// The others are saved per day, or only once the whole step is complete.
    var hasLoggedTime: Bool {
        self == .weighIn || self == .caffeineLog || self == .workoutOrMVS
    }
}
