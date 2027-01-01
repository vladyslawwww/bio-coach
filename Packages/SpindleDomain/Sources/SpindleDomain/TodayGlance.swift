public import Foundation

/// One day, small enough for a widget, a notification or a watch face.
public struct TodayGlance: Codable, Equatable, Sendable {
    /// Something left to do.
    public struct Step: Codable, Hashable, Identifiable, Sendable {
        public let id: String
        public let title: String
        public let detail: String
        public let kind: RoutineItemKind
        public let slot: RoutineSlot
        /// True when a tap finishes it. Otherwise the step opens where a value is entered.
        public let finishesWithTap: Bool

        public init(
            id: String,
            title: String,
            detail: String,
            kind: RoutineItemKind,
            slot: RoutineSlot,
            finishesWithTap: Bool
        ) {
            self.id = id
            self.title = title
            self.detail = detail
            self.kind = kind
            self.slot = slot
            self.finishesWithTap = finishesWithTap
        }
    }

    /// One of the five goals.
    public struct Goal: Codable, Equatable, Identifiable, Sendable {
        public let pillar: PillarKind
        /// `nil` until the pillar has any data.
        public let progress: Double?
        public let reading: String

        public var id: PillarKind {
            pillar
        }

        public var isMet: Bool {
            (progress ?? 0) >= 1
        }

        public init(pillar: PillarKind, progress: Double?, reading: String) {
            self.pillar = pillar
            self.progress = progress
            self.reading = reading
        }
    }

    public struct Water: Codable, Equatable, Sendable {
        public let loggedMillilitres: Int
        public let routine: WaterRoutine

        public init(loggedMillilitres: Int, routine: WaterRoutine) {
            self.loggedMillilitres = loggedMillilitres
            self.routine = routine
        }

        public var progress: Double {
            min(1, max(0, Double(loggedMillilitres) / Double(routine.dailyGoalMillilitres)))
        }

        public var bottlesLeft: Int {
            let left = routine.dailyGoalMillilitres - loggedMillilitres
            return left <= 0 ? 0 : (left - 1) / routine.bottleAmountMillilitres + 1
        }
    }

    /// When a part of the day begins.
    public struct SlotStart: Codable, Equatable, Sendable {
        public let slot: RoutineSlot
        public let date: Date

        public init(slot: RoutineSlot, date: Date) {
            self.slot = slot
            self.date = date
        }
    }

    public let dayID: String
    public let isPaused: Bool
    public let steps: [Step]
    public let goals: [Goal]
    public let water: Water
    /// In order, the first at the start of the day.
    public let slotStarts: [SlotStart]

    public init(
        dayID: String, isPaused: Bool, steps: [Step], goals: [Goal], water: Water, slotStarts: [SlotStart]
    ) {
        self.dayID = dayID
        self.isPaused = isPaused
        self.steps = steps
        self.goals = goals
        self.water = water
        self.slotStarts = slotStarts
    }

    public var goalsMet: Int {
        goals.count(where: \.isMet)
    }

    /// What is left in the part of the day that `date` falls in.
    public func steps(at date: Date) -> [Step] {
        let slot = slotStarts.last { $0.date <= date }?.slot
        return steps.filter { $0.slot == slot }
    }

    /// The same day with goals read earlier, for when health data cannot be read.
    public func replacingGoals(with goals: [Goal]) -> Self {
        Self(
            dayID: dayID,
            isPaused: isPaused,
            steps: steps,
            goals: goals,
            water: water,
            slotStarts: slotStarts
        )
    }
}
