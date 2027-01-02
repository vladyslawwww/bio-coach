public import Foundation
public import SpindleDomain

/// Offline personal recaps for calendar periods and earned milestones. Only pages backed by real evidence are
/// included; empty pages and empty recaps are omitted.
public struct PersonalRecap: Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Hashable, Sendable {
        case week
        case month
        case quarter
        case year
        case milestone

        public var shortTitle: String {
            switch self {
            case .week: "Week"
            case .month: "Month"
            case .quarter: "Quarter"
            case .year: "Year"
            case .milestone: "Milestone"
            }
        }
    }

    public struct Bar: Equatable, Identifiable, Sendable {
        public let id: String
        public let label: String
        public let valueText: String
        public let fill: Double
        public let pillar: PillarKind
        public let isMuted: Bool

        public init(
            id: String,
            label: String,
            valueText: String,
            fill: Double,
            pillar: PillarKind,
            isMuted: Bool = false
        ) {
            self.id = id
            self.label = label
            self.valueText = valueText
            self.fill = min(1, max(0, fill))
            self.pillar = pillar
            self.isMuted = isMuted
        }
    }

    public struct Page: Equatable, Identifiable, Sendable {
        public let id: String
        public let eyebrow: String
        public let headline: String
        public let detail: String
        public let pillar: PillarKind?
        public let scene: NextAction
        public let bars: [Bar]
        public let isPattern: Bool
        public let facts: [String]

        public init(
            id: String,
            eyebrow: String,
            headline: String,
            detail: String,
            pillar: PillarKind?,
            scene: NextAction,
            bars: [Bar] = [],
            isPattern: Bool = false,
            facts: [String] = []
        ) {
            self.id = id
            self.eyebrow = eyebrow
            self.headline = headline
            self.detail = detail
            self.pillar = pillar
            self.scene = scene
            self.bars = bars
            self.isPattern = isPattern
            self.facts = facts
        }
    }

    public let id: String
    public let kind: Kind
    public let title: String
    public let periodLabel: String
    public let startDate: Date
    public let endDate: Date
    public let pages: [Page]

    public init(
        id: String,
        kind: Kind,
        title: String,
        periodLabel: String,
        startDate: Date,
        endDate: Date,
        pages: [Page]
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.periodLabel = periodLabel
        self.startDate = startDate
        self.endDate = endDate
        self.pages = pages
    }

    /// All non-empty recaps available at `input.referenceDate`, preferring the current calendar period and
    /// falling back to the immediately preceding completed period when the current one has nothing yet.
    public static func available(
        input: HistoricalAnalytics3DEngine.Input,
        thresholds: PillarGoalThresholds = .standard,
        bodyGoal: BodyGoal? = nil,
        hiddenPatterns: Set<String> = []
    ) -> [Self] {
        var result: [Self] = []
        for kind in [Kind.week, .month, .quarter, .year] {
            if let current = build(
                kind: kind,
                containing: input.referenceDate,
                input: input,
                thresholds: thresholds,
                bodyGoal: bodyGoal,
                hiddenPatterns: hiddenPatterns
            ) {
                result.append(current)
            } else if
                let previousAnchor = previousPeriodAnchor(
                    kind: kind,
                    from: input.referenceDate,
                    calendar: input.calendar
                ),
                let previous = build(
                    kind: kind,
                    containing: previousAnchor,
                    input: input,
                    thresholds: thresholds,
                    bodyGoal: bodyGoal,
                    hiddenPatterns: hiddenPatterns
                )
            {
                result.append(previous)
            }
        }
        if let milestone = milestoneRecap(input: input, bodyGoal: bodyGoal) {
            result.append(milestone)
        }
        return result
    }

    /// Builds one recap for the exact calendar period containing `date`, excluding any data after
    /// `input.referenceDate`. Returns `nil` if the period has no specific, supported pages.
    public static func build(
        kind: Kind,
        containing date: Date,
        input: HistoricalAnalytics3DEngine.Input,
        thresholds: PillarGoalThresholds = .standard,
        bodyGoal: BodyGoal? = nil,
        hiddenPatterns: Set<String> = []
    ) -> Self? {
        if kind == .milestone {
            return milestoneRecap(input: input, bodyGoal: bodyGoal)
        }
        guard
            let rawBounds = periodBounds(kind: kind, containing: date, calendar: input.calendar),
            rawBounds.start <= input.referenceDate else { return nil }
        let effectiveEnd = min(rawBounds.end, input.referenceDate)
        let label = formatPeriodLabel(kind: kind, bounds: rawBounds, calendar: input.calendar)
        let context = PeriodContext(
            kind: kind,
            bounds: rawBounds,
            effectiveEnd: effectiveEnd,
            label: label,
            input: input,
            thresholds: thresholds,
            bodyGoal: bodyGoal,
            hiddenPatterns: hiddenPatterns
        )
        let pages = buildCalendarPages(context: context)
        guard !pages.isEmpty else { return nil }
        let startKey = DailyHealthSnapshot.dayIdentifier(for: rawBounds.start, calendar: input.calendar)
        return Self(
            id: "\(kind.rawValue)-\(startKey)",
            kind: kind,
            title: kind.shortTitle,
            periodLabel: label,
            startDate: rawBounds.start,
            endDate: effectiveEnd,
            pages: pages
        )
    }
}

extension PersonalRecap {
    struct PeriodBounds {
        let start: Date
        /// Inclusive last instant of the calendar period (1 second before next period start).
        let end: Date
        /// First day of the next calendar period, used for exclusive upper-bound checks.
        let nextStart: Date
    }

    struct PeriodContext {
        let kind: Kind
        let bounds: PeriodBounds
        let effectiveEnd: Date
        let label: String
        let input: HistoricalAnalytics3DEngine.Input
        let thresholds: PillarGoalThresholds
        let bodyGoal: BodyGoal?
        /// Links the user asked not to see again.
        let hiddenPatterns: Set<String>

        func contains(_ date: Date) -> Bool {
            date >= bounds.start && date < bounds.nextStart && date <= input.referenceDate
        }

        var isComplete: Bool {
            input.referenceDate >= bounds.end
        }
    }

    static func periodBounds(kind: Kind, containing date: Date, calendar: Calendar) -> PeriodBounds? {
        let interval: DateInterval?
        switch kind {
        case .week:
            interval = calendar.dateInterval(of: .weekOfYear, for: date)
        case .month:
            interval = calendar.dateInterval(of: .month, for: date)
        case .quarter:
            let comps = calendar.dateComponents([.year, .month], from: date)
            guard let year = comps.year, let month = comps.month else { return nil }
            let startMonth = ((month - 1) / 3) * 3 + 1
            guard
                let start = calendar.date(from: DateComponents(year: year, month: startMonth, day: 1)),
                let next = calendar.date(byAdding: .month, value: 3, to: start)
            else { return nil }
            interval = DateInterval(start: start, end: next)
        case .year:
            interval = calendar.dateInterval(of: .year, for: date)
        case .milestone:
            return nil
        }
        guard let interval, interval.end > interval.start else { return nil }
        return PeriodBounds(
            start: interval.start,
            end: interval.end.addingTimeInterval(-1),
            nextStart: interval.end
        )
    }

    static func previousPeriodAnchor(kind: Kind, from date: Date, calendar: Calendar) -> Date? {
        guard let current = periodBounds(kind: kind, containing: date, calendar: calendar) else { return nil }
        return calendar.date(byAdding: .day, value: -1, to: current.start)
    }

    static func formatPeriodLabel(kind: Kind, bounds: PeriodBounds, calendar: Calendar) -> String {
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
        switch kind {
        case .week:
            let endDay = calendar.date(byAdding: .day, value: -1, to: bounds.nextStart) ?? bounds.end
            return "\(bounds.start.formatted(style.day().month(.abbreviated))) to "
                + endDay.formatted(style.day().month(.abbreviated))
        case .month:
            return bounds.start.formatted(style.month(.wide).year())
        case .quarter:
            let endDay = calendar.date(byAdding: .day, value: -1, to: bounds.nextStart) ?? bounds.end
            return "\(bounds.start.formatted(style.month(.wide))) to "
                + endDay.formatted(style.month(.wide).year())
        case .year:
            return bounds.start.formatted(style.year())
        case .milestone:
            return "Milestone"
        }
    }
}
