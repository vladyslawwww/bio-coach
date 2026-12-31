public import BioCoachDomain
public import Foundation

/// One pillar unwound: its own chart, the point in words, and what that point rests on.
public struct PillarStrand: Equatable, Sendable {
    public struct Sample: Equatable, Identifiable, Sendable {
        public let day: Date
        public let value: Double
        /// Today is still filling up, so it is drawn but left out of the sentence.
        public let isPartial: Bool

        public var id: Date {
            day
        }
    }

    public struct Fact: Equatable, Identifiable, Sendable {
        public let label: String
        public let value: String

        public var id: String {
            label
        }

        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    public static let windowDays = 28

    public let pillar: PillarKind
    public let measure: String
    public let unit: String
    public let samples: [Sample]
    /// `nil` until there is something to say.
    public let takeaway: String?
    public let goal: Double?
    public let facts: [Fact]

    public static func build(
        _ pillar: PillarKind,
        input: HistoricalAnalytics3DEngine.Input,
        thresholds: PillarGoalThresholds = .standard
    ) -> Self {
        let source = StrandSource(pillar: pillar, input: input, thresholds: thresholds)
        let samples = source.samples()
        let settled = samples.filter { !$0.isPartial }.map(\.value)
        return Self(
            pillar: pillar,
            measure: source.measure,
            unit: source.unit,
            samples: samples,
            takeaway: ChartTakeaway.sentence(
                values: settled.isEmpty ? samples.map(\.value) : settled,
                unit: source.unit,
                noun: source.noun
            ),
            goal: source.goal,
            facts: source.facts(samples: samples)
        )
    }
}
