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
    /// So widgets keep the same colours as the app.
    public let look: SkyLook

    public init(
        dayID: String,
        isPaused: Bool,
        steps: [Step],
        goals: [Goal],
        water: Water,
        slotStarts: [SlotStart],
        look: SkyLook = .day
    ) {
        self.dayID = dayID
        self.isPaused = isPaused
        self.steps = steps
        self.goals = goals
        self.water = water
        self.slotStarts = slotStarts
        self.look = look
    }

    public var goalsMet: Int {
        goals.count(where: \.isMet)
    }

    /// Goals with any data. One that was never used cannot hold up the day.
    public var goalsInUse: Int {
        goals.count { $0.progress != nil }
    }

    /// Every goal in use is met, so the steps that are left are optional.
    public var isCovered: Bool {
        goalsInUse > 0 && goalsMet == goalsInUse
    }

    /// What is left in the part of the day that `date` falls in.
    public func steps(at date: Date) -> [Step] {
        let slot = slotStarts.last { $0.date <= date }?.slot
        return steps.filter { $0.slot == slot }
    }

    /// The day as it will look once `action` is saved, for a device that waits for the answer.
    public func applying(_ action: SurfaceAction) -> Self {
        switch action {
        case .logBottle:
            addingBottle()
        case let .finishStep(id, dayID):
            if dayID != self.dayID {
                self
            } else if steps.contains(where: { $0.id == id && $0.kind == .hydrationTarget }) {
                addingBottle()
            } else {
                replacing(steps: steps.filter { $0.id != id }, water: water)
            }
        }
    }

    private func addingBottle() -> Self {
        let water = Water(
            loggedMillilitres: water.loggedMillilitres + water.routine.bottleAmountMillilitres,
            routine: water.routine
        )
        let left = water.bottlesLeft > 0 ? steps : steps.filter { $0.kind != .hydrationTarget }
        return replacing(steps: left, water: water)
    }

    private func replacing(steps: [Step], water: Water) -> Self {
        Self(
            dayID: dayID,
            isPaused: isPaused,
            steps: steps,
            goals: goals,
            water: water,
            slotStarts: slotStarts,
            look: look
        )
    }
}
