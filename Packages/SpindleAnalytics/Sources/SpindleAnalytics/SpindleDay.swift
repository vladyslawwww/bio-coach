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
    public let next: NextStep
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
        return Self(
            bands: bands,
            next: next(bands: bands, due: due.first, slot: routine.activeSlot, input: input),
            nextItem: due.first
        )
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

    private static func next(
        bands: [SpindleBand],
        due: EvaluatedRoutineItem?,
        slot: RoutineSlot,
        input: HistoricalAnalytics3DEngine.Input
    ) -> NextStep {
        let wellness = input.wellnessSnapshot
        let next = NextStep(
            due: due.map { TodayGlance.Step($0, supplements: wellness.supplements) },
            goals: bands.map(TodayGlance.Goal.init),
            water: TodayGlance.Water(wellness, on: input.referenceDate, calendar: input.calendar),
            slot: slot
        )
        guard bands.contains(where: { $0.progress != nil }) else {
            return NextStep(
                action: next.action,
                headline: "Start with one thing.",
                detail: "Whatever you log shows up here.",
                pillar: nil
            )
        }
        guard !isCovered(bands), let night = shortNight(input: input) else { return next }
        let trained = bands.first { $0.pillar == .strength }?.isWound ?? false
        return NextStep(
            action: next.action,
            headline: trained ? "Short night." : "Short night. Keep it light.",
            detail: night,
            pillar: .sleep
        )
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
