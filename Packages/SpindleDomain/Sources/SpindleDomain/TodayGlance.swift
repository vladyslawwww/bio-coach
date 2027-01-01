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
        /// What would move it on now. `nil` when nothing should, because it was skipped or already overshot.
        public let next: NextAction?

        public var id: PillarKind {
            pillar
        }

        public var isMet: Bool {
            (progress ?? 0) >= 1
        }

        public init(pillar: PillarKind, progress: Double?, reading: String, next: NextAction? = nil) {
            self.pillar = pillar
            self.progress = progress
            self.reading = reading
            self.next = next
        }

        /// Asks for nothing more today.
        var settled: Self {
            Self(pillar: pillar, progress: progress, reading: reading)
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
    /// Last night in words, when it was well under the usual.
    public let shortNight: String?
    /// So widgets keep the same colours as the app.
    public let look: SkyLook
    /// So the Watch stands still when the app does.
    public let isCalm: Bool

    public init(
        dayID: String,
        isPaused: Bool,
        steps: [Step],
        goals: [Goal],
        water: Water,
        slotStarts: [SlotStart],
        shortNight: String? = nil,
        look: SkyLook = .day,
        isCalm: Bool = false
    ) {
        self.dayID = dayID
        self.isPaused = isPaused
        self.steps = steps
        self.goals = goals
        self.water = water
        self.slotStarts = slotStarts
        self.shortNight = shortNight
        self.look = look
        self.isCalm = isCalm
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
                finishing(id)
            }
        }
    }

    private func addingBottle() -> Self {
        let water = Water(
            loggedMillilitres: water.loggedMillilitres + water.routine.bottleAmountMillilitres,
            routine: water.routine
        )
        guard water.bottlesLeft == 0 else { return replacing(steps: steps, goals: goals, water: water) }
        return replacing(
            steps: steps.filter { $0.kind != .hydrationTarget },
            goals: goals.map { $0.next == .drink ? $0.settled : $0 },
            water: water
        )
    }

    /// The goals wait for the iPhone, but the day must not ask again for what was just done.
    private func finishing(_ id: String) -> Self {
        let kind = steps.first { $0.id == id }?.kind
        return replacing(
            steps: steps.filter { $0.id != id },
            goals: goals.map { goal in
                let isSettled = switch kind {
                case .eveningCloseout: true
                case .workoutOrMVS: goal.next == .train
                case .moodEnergyCheckIn: goal.next == .checkIn
                default: false
                }
                return isSettled ? goal.settled : goal
            },
            water: water
        )
    }

    private func replacing(steps: [Step], goals: [Goal], water: Water) -> Self {
        Self(
            dayID: dayID,
            isPaused: isPaused,
            steps: steps,
            goals: goals,
            water: water,
            slotStarts: slotStarts,
            shortNight: shortNight,
            look: look,
            isCalm: isCalm
        )
    }
}
