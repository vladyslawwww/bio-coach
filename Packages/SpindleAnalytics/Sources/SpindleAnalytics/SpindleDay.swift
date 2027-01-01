import Foundation
public import SpindleDomain

/// One pillar as the day screen shows it: a band of thread that fills as the day goes on.
public struct SpindleBand: Equatable, Identifiable, Sendable {
    public let pillar: PillarKind
    /// `nil` until this pillar has any data, so the app grows with what it knows.
    public let progress: Double?
    public let reading: String
    public let parts: [PillarPart]
    /// What would move it on now, if anything should.
    public let next: NextAction?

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
    /// The same step the widgets and the Watch show.
    public let next: NextStep
    public let nextItem: EvaluatedRoutineItem?

    /// Every goal in use is met, so anything still open is an offer and not a duty.
    public let isCovered: Bool

    public func listTitle(open: Int) -> String {
        open == 0 ? "Today's list" : "Today's list, \(open) \(isCovered ? "optional" : "left")"
    }

    public static func build(
        input: HistoricalAnalytics3DEngine.Input,
        routine: DailyRoutineEvaluation,
        thresholds: PillarGoalThresholds = .standard
    ) -> Self {
        let bands = bands(input: input, routine: routine, thresholds: thresholds)
        let glance = TodayGlance(bands: bands, routine: routine, input: input)
        return Self(
            bands: bands,
            next: glance.next(in: routine.activeSlot),
            nextItem: glance.isPaused ? nil : routine.dueItems(for: routine.activeSlot).first,
            isCovered: glance.isCovered
        )
    }

    private static func bands(
        input: HistoricalAnalytics3DEngine.Input,
        routine: DailyRoutineEvaluation,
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
            let parts = isKnown ? today?.parts ?? [] : []
            return SpindleBand(
                pillar: pillar,
                progress: isKnown ? today
                    .map { $0.status.isMetOrProtected ? 1 : min(0.95, $0.progress) } : nil,
                reading: isKnown ? today?.actualSummary ?? "Nothing yet today" : pillar.firstStep,
                parts: parts,
                next: routine.next(for: pillar, parts: parts)
            )
        }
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
