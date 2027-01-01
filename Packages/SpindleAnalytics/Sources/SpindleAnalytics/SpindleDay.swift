import Foundation
public import SpindleDomain

/// One pillar as the day screen shows it: a band of thread that fills as the day goes on.
public struct SpindleBand: Equatable, Identifiable, Sendable {
    public let pillar: PillarKind
    /// `nil` until this pillar has any data, so the app grows with what it knows.
    public let progress: Double?
    public let reading: String
    public let parts: [PillarPart]

    public var id: PillarKind {
        pillar
    }

    public var isWound: Bool {
        progress.map { $0 >= 1 } ?? false
    }
}

/// The day in one sentence, one next step and five bands.
public struct SpindleDay: Equatable, Sendable {
    /// Days searched for any sign of a pillar before its band is left out.
    static let knownWindowDays = 28

    public let bands: [SpindleBand]
    public let headline: String
    public let detail: String
    public let nextItem: EvaluatedRoutineItem?

    /// Every goal in use is met, so anything still open is an offer and not a duty.
    public var isCovered: Bool {
        Self.isCovered(bands)
    }

    private static func isCovered(_ bands: [SpindleBand]) -> Bool {
        let inUse = bands.filter { $0.progress != nil }
        return !inUse.isEmpty && inUse.allSatisfy(\.isWound)
    }

    public func listTitle(open: Int) -> String {
        open == 0 ? "Today's list" : "Today's list, \(open) \(isCovered ? "optional" : "left")"
    }

    public static func build(
        input: HistoricalAnalytics3DEngine.Input,
        routine: DailyRoutineEvaluation,
        thresholds: PillarGoalThresholds = .standard
    ) -> Self {
        let bands = bands(input: input, thresholds: thresholds)
        let due = routine.dueItems(for: routine.activeSlot)
        let copy = copy(bands: bands, due: due, slot: routine.activeSlot, input: input)
        return Self(bands: bands, headline: copy.0, detail: copy.1, nextItem: due.first)
    }

    private static func bands(
        input: HistoricalAnalytics3DEngine.Input,
        thresholds: PillarGoalThresholds
    ) -> [SpindleBand] {
        let start = input.calendar.date(
            byAdding: .day, value: 1 - knownWindowDays, to: input.referenceDate
        ) ?? input.referenceDate
        let days = PillarCalendarEngine.range(
            from: start, to: input.referenceDate, input: input, thresholds: thresholds
        )
        return PillarKind.allCases.map { pillar in
            let isKnown = days.contains { day in
                // Protected days are rest, which says nothing on its own.
                day.detail(for: pillar).map { $0.status != .protected && $0.progress > 0 } ?? false
            }
            let today = days.last?.detail(for: pillar)
            return SpindleBand(
                pillar: pillar,
                progress: isKnown ? today
                    .map { $0.status.isMetOrProtected ? 1 : min(0.95, $0.progress) } : nil,
                reading: isKnown ? today?.actualSummary ?? "Nothing yet today" : pillar.firstStep,
                parts: isKnown ? today?.parts ?? [] : []
            )
        }
    }

    private static func copy(
        bands: [SpindleBand],
        due: [EvaluatedRoutineItem],
        slot: RoutineSlot,
        input: HistoricalAnalytics3DEngine.Input
    ) -> (String, String) {
        guard bands.contains(where: { $0.progress != nil }) else {
            return ("Start with one thing.", "Whatever you log shows up here.")
        }
        if isCovered(bands) {
            let open = due.first.map { "\($0.item.title) is still there if you want it." }
            return ("Today is covered.", open ?? "Nothing else needs you today.")
        }
        if let night = shortNight(input: input) {
            let trained = bands.first { $0.pillar == .strength }?.isWound ?? false
            return (trained ? "Short night." : "Short night. Keep it light.", night)
        }
        guard let first = due.first else {
            let wound = bands.count { $0.isWound }
            let inUse = bands.count { $0.progress != nil }
            return ("Nothing left \(slot.moment).", "\(wound) of \(inUse) goals met.")
        }
        let count = due.count == 1 ? "One thing" : "\(due.count) things"
        return ("\(count) left \(slot.moment).", "First up: \(first.item.title).")
    }

    /// Reports last night only when it is well under the reader's own usual, never against a general norm.
    private static func shortNight(input: HistoricalAnalytics3DEngine.Input) -> String? {
        let calendar = input.calendar
        let todayID = DailyHealthSnapshot.dayIdentifier(for: input.referenceDate, calendar: calendar)
        let earliest = calendar.date(byAdding: .day, value: -14, to: input.referenceDate) ?? input
            .referenceDate
        let earlier = input.healthSnapshots
            .filter { $0.id < todayID && $0.day >= calendar.startOfDay(for: earliest) }
            .compactMap(\.sleep?.durationHours).filter { $0.isFinite && $0 > 0 }
        guard
            earlier.count >= 5,
            let last = input.healthSnapshots.last(where: { $0.id == todayID })?.sleep?.durationHours,
            last.isFinite, last > 0 else { return nil }
        let usual = earlier.reduce(0, +) / Double(earlier.count)
        guard usual - last >= 0.75 else { return nil }
        let gap = SpindleDuration.text(hours: usual - last)
        return "You slept \(SpindleDuration.text(hours: last)), \(gap) under your usual."
    }
}

public enum SpindleDuration {
    public static func text(hours: Double) -> String {
        let minutes = Int((max(0, hours) * 60).rounded())
        guard minutes >= 60 else { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }
}

extension PillarKind {
    /// What adds this pillar's first thread.
    var firstStep: String {
        switch self {
        case .food: "Starts with food or water"
        case .movement: "Starts with your steps"
        case .strength: "Starts with one set"
        case .mind: "Starts with a check-in"
        case .sleep: "Starts with one night"
        }
    }
}
