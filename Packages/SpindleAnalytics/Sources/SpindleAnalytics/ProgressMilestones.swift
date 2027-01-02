public import Foundation
public import SpindleDomain

/// Milestones that reflect real recorded work and adjust their date range from recent pace.
public struct ProgressMilestones: Equatable, Sendable {
    public enum Kind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
        case workouts
        case bodyGoal
        case lift
        case steps
        case distanceOnFoot
    }

    public enum Unit: String, Codable, Equatable, Hashable, Sendable {
        case workouts
        case kilograms
        case centimeters
        case steps
        case kilometers

        public var symbol: String {
            switch self {
            case .workouts: "workouts"
            case .kilograms: "kg"
            case .centimeters: "cm"
            case .steps: "steps"
            case .kilometers: "km"
            }
        }
    }

    public struct Item: Equatable, Identifiable, Sendable {
        public let id: String
        public let kind: Kind
        public let pillar: PillarKind
        public let title: String
        public let unit: Unit
        public let current: Double
        public let start: Double
        public let target: Double
        public let remaining: Double
        public let progress: Double
        public let expectedDates: ClosedRange<Date>?
        public let earned: [Double]
        public let remainingText: String
        public let doneText: String

        public init(
            id: String,
            kind: Kind,
            pillar: PillarKind,
            title: String,
            unit: Unit,
            current: Double,
            start: Double,
            target: Double,
            remaining: Double,
            progress: Double,
            expectedDates: ClosedRange<Date>?,
            earned: [Double],
            remainingText: String,
            doneText: String
        ) {
            self.id = id
            self.kind = kind
            self.pillar = pillar
            self.title = title
            self.unit = unit
            self.current = current
            self.start = start
            self.target = target
            self.remaining = max(0, remaining)
            self.progress = min(1, max(0, progress))
            self.expectedDates = expectedDates
            self.earned = earned
            self.remainingText = remainingText
            self.doneText = doneText
        }
    }

    public struct Earned: Equatable, Identifiable, Sendable {
        public let id: String
        public let kind: Kind
        public let pillar: PillarKind
        public let title: String
        public let value: Double
        public let unit: Unit

        public init(
            id: String,
            kind: Kind,
            pillar: PillarKind,
            title: String,
            value: Double,
            unit: Unit
        ) {
            self.id = id
            self.kind = kind
            self.pillar = pillar
            self.title = title
            self.value = value
            self.unit = unit
        }
    }

    public let items: [Item]
    public let earned: [Earned]
    public let trainingDaysThisWeek: Int

    /// The milestone with the soonest estimated date, or the furthest along when none has an estimate.
    public var next: Item? {
        items.first
    }

    public init(input: HistoricalAnalytics3DEngine.Input, bodyGoal: BodyGoal? = nil) {
        let workout = Self.workoutTrack(input: input)
        let body = bodyGoal.flatMap { Self.bodyTrack(goal: $0, input: input) }
        let lifts = Self.liftTracks(input: input)
        let steps = Self.stepsTrack(input: input)
        let distance = Self.distanceTrack(input: input)

        let built = [workout, body, steps, distance].compactMap(\.self) + lifts
        items = built.compactMap(\.item).sorted(by: Self.displayOrder)
        earned = built.flatMap(\.earned)
        trainingDaysThisWeek = Self.trainingDaysThisWeek(input: input)
    }

    private static func displayOrder(_ lhs: Item, _ rhs: Item) -> Bool {
        switch (lhs.expectedDates, rhs.expectedDates) {
        case let (left?, right?):
            if left.lowerBound != right.lowerBound {
                return left.lowerBound < right.lowerBound // mutant-equivalent: equality excluded by != guard
            }
            if left.upperBound != right.upperBound {
                return left.upperBound < right.upperBound // mutant-equivalent: equality excluded by != guard
            }
        case (.some, .none):
            return true
        case (.none, .some):
            return false
        case (.none, .none):
            break
        }
        if lhs.progress != rhs.progress {
            return lhs.progress > rhs.progress
        }
        return lhs.id < rhs.id
    }
}
