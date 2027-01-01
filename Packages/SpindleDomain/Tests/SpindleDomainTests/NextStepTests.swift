import Foundation
import SpindleDomain
import Testing

@Suite("What is next, in the same words everywhere")
struct NextStepTests {
    private let water = TodayGlance.Water(loggedMillilitres: 500, routine: .standard)

    private func step(_ kind: RoutineItemKind) -> TodayGlance.Step {
        .init(
            id: "a",
            title: "Morning stack",
            detail: "0/2 taken",
            kind: kind,
            slot: .morning,
            finishesWithTap: true
        )
    }

    private func goals(_ progress: Double?...) -> [TodayGlance.Goal] {
        zip(PillarKind.allCases, progress).map {
            .init(pillar: $0, progress: $1, reading: "\($0.title) reading")
        }
    }

    private func next(
        _ due: RoutineItemKind?, _ goals: [TodayGlance.Goal], slot: RoutineSlot = .daytime
    ) -> NextStep {
        NextStep(due: due.map(step), goals: goals, water: water, slot: slot)
    }

    @Test("A due step names its action", arguments: [
        (RoutineItemKind.weighIn, NextAction.weighIn), (.bodyMeasurements, .weighIn), (
            .hydrationTarget,
            .drink
        ),
        (.morningSupplements, .drink), (.eveningSupplements, .drink), (.caffeineLog, .drink),
        (.workoutOrMVS, .train), (.moodEnergyCheckIn, .checkIn), (.eveningCloseout, .windDown),
    ])
    func due(kind: RoutineItemKind, action: NextAction) {
        #expect(next(kind, goals(0.5, 0, nil, nil, nil)).action == action)
    }

    @Test("Water says what is left, and never less than nothing")
    func waterLeft() {
        let left = water.routine.dailyGoalMillilitres - 500
        #expect(next(.hydrationTarget, goals(0.5)).detail == "\(left.formatted()) mL to go today.")
        let full = TodayGlance.Water(loggedMillilitres: 90000, routine: .standard)
        let over = NextStep(due: step(.hydrationTarget), goals: goals(0.5), water: full, slot: .daytime)
        #expect(over.detail == "0 mL to go today.")
    }

    @Test("Training shows the week once there is one")
    func training() {
        #expect(next(.workoutOrMVS, goals(0.1, 0.1, 0.5)).detail == "Strength reading")
        #expect(next(.workoutOrMVS, goals(0.1, 0.1, nil)).detail == "0/2 taken")
    }

    @Test("With nothing due, the first open goal is next, but never last night's sleep")
    func openGoal() {
        #expect(next(nil, goals(0.5, 0, 0, 0, 1)).action == .eat)
        #expect(next(nil, goals(1, 0.3, 0, 0, 1)).action == .walk)
        #expect(next(nil, goals(1, 0.3, 0, 0, 1)).detail == "Movement reading")
        #expect(next(nil, goals(1, 1, 0, 0, 1)).action == .train)
        #expect(next(nil, goals(1, nil, 1, 0, 1)).action == .checkIn)
        #expect(next(nil, goals(1, 1, 1, 1, 0.5)).action == .rest)
        #expect(next(nil, goals(1, 1, 1, 1, 0.5), slot: .evening).action == .windDown)
    }

    @Test("A covered day stays covered, and what is left is only offered")
    func covered() {
        #expect(next(nil, goals(1, 1, nil, 1, 1)).detail == "Nothing else needs you today.")
        let optional = next(.morningSupplements, goals(1, 1, 1, 1, 1))
        #expect(optional.action == .covered)
        #expect(optional.detail == "Morning stack is still there if you want it.")
        #expect(next(nil, goals(nil, nil)).action == .rest)
    }

    @Test("The glance uses the part of the day, and a pause asks for nothing")
    func glance() {
        func day(paused: Bool) -> TodayGlance {
            TodayGlance(
                dayID: "d",
                isPaused: paused,
                steps: [step(.weighIn)],
                goals: goals(0.5),
                water: water,
                slotStarts: [
                    .init(slot: .morning, date: Date(timeIntervalSince1970: 0)),
                    .init(slot: .evening, date: Date(timeIntervalSince1970: 100)),
                ]
            )
        }
        #expect(day(paused: false).next(at: Date(timeIntervalSince1970: 50)).action == .weighIn)
        #expect(day(paused: false).next(at: Date(timeIntervalSince1970: 100)).action == .eat)
        #expect(day(paused: true).next(at: Date(timeIntervalSince1970: 50))
            .headline == "Your routine is paused.")
    }
}
