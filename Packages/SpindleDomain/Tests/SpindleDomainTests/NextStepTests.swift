import Foundation
import SpindleDomain
import Testing

@Suite("What is next, in the same words everywhere")
struct NextStepTests {
    private func step(_ kind: RoutineItemKind, slot: RoutineSlot) -> TodayGlance.Step {
        .init(
            id: "a",
            title: "Morning stack",
            detail: "0/2 taken",
            kind: kind,
            slot: slot,
            finishesWithTap: true
        )
    }

    private func goals(_ progress: Double?...) -> [TodayGlance.Goal] {
        let actions: [NextAction?] = [.eat, .walk, .train, .checkIn, nil]
        return zip(zip(PillarKind.allCases, actions), progress).map {
            .init(pillar: $0.0, progress: $1, reading: "\($0.0.title) reading", next: $0.1)
        }
    }

    private func day(
        _ due: RoutineItemKind?,
        _ goals: [TodayGlance.Goal],
        slot: RoutineSlot = .daytime,
        logged: Int = 500,
        paused: Bool = false,
        shortNight: String? = nil
    ) -> TodayGlance {
        TodayGlance(
            dayID: "d",
            isPaused: paused,
            steps: due.map { [step($0, slot: slot)] } ?? [],
            goals: goals,
            water: .init(loggedMillilitres: logged, routine: .standard),
            slotStarts: [
                .init(slot: .morning, date: Date(timeIntervalSince1970: 0)),
                .init(slot: .evening, date: Date(timeIntervalSince1970: 100)),
            ],
            shortNight: shortNight
        )
    }

    private func next(
        _ due: RoutineItemKind?, _ goals: [TodayGlance.Goal], slot: RoutineSlot = .daytime
    ) -> NextStep {
        day(due, goals, slot: slot).next(in: slot)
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
        #expect(next(.hydrationTarget, goals(0.5)).detail == "\(1000.formatted()) mL to go today.")
        let over = day(.hydrationTarget, goals(0.5), logged: 90000).next(in: .daytime)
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

    @Test("Before anything is logged, the day asks for one thing")
    func firstUse() {
        let first = next(.weighIn, goals(nil, nil))
        #expect(first.headline == "Start with one thing.")
        #expect(first.action == .weighIn)
    }

    @Test("A goal that nothing should move is passed over")
    func nothingMovesIt() {
        var goals = goals(0.5, 0.3, 1, 1, 1)
        goals[0] = .init(pillar: .food, progress: 0.5, reading: "2,600 of 2,000 kcal")
        #expect(next(nil, goals).action == .walk)
        goals[1] = .init(pillar: .movement, progress: 0.3, reading: "")
        #expect(next(nil, goals, slot: .evening).action == .windDown)
    }

    @Test("Water that is left asks for a drink, not for food")
    func water() {
        let drink = next(nil, [.init(pillar: .food, progress: 0.5, reading: "500 of 1,500 mL", next: .drink)])
        #expect(drink.headline == "Time for a drink.")
        #expect(drink.detail == "\(1000.formatted()) mL to go today.")
    }

    @Test("A short night is mentioned where it matters")
    func shortNight() {
        func next(_ due: RoutineItemKind?, _ goals: [TodayGlance.Goal]) -> NextStep {
            day(due, goals, shortNight: "You slept 5 h.").next(in: .daytime)
        }
        #expect(next(.workoutOrMVS, goals(0.5)).detail == "You slept 5 h. Keep it light.")
        #expect(next(nil, goals(1, 1, 0.5)).pillar == .sleep)
        #expect(next(.hydrationTarget, goals(0.5)).pillar == .food)
        #expect(next(nil, goals(1, 1, 1, 1, 0.5)).detail == "You slept 5 h.")
        #expect(next(nil, goals(1, 1)).action == .covered)
    }

    @Test("What was finished on the Watch is not asked for again while the iPhone answers")
    func finished() {
        let trained = day(.workoutOrMVS, goals(1, 1, 0.5, 0.5)).applying(.finishStep(id: "a", dayID: "d"))
        #expect(trained.next(in: .daytime).action == .checkIn)
        let closed = day(.eveningCloseout, goals(1, 0.2, 0.5), slot: .evening)
            .applying(.finishStep(id: "a", dayID: "d"))
        #expect(closed.next(in: .evening).action == .windDown)
        #expect(closed.goals.map(\.progress) == [1, 0.2, 0.5])
    }

    @Test("The last bottle ends the request for water, and a supplement does not")
    func lastBottle() {
        let thirsty = [TodayGlance.Goal(pillar: .food, progress: 0.5, reading: "", next: .drink)]
        let one = day(nil, thirsty, logged: 0).applying(.logBottle)
        #expect(one.next(in: .daytime).action == .drink)
        #expect(one.applying(.logBottle).next(in: .daytime).action == .rest)
        let stack = day(.morningSupplements, thirsty).applying(.finishStep(id: "a", dayID: "d"))
        #expect(stack.next(in: .daytime).headline == "Time for a drink.")
    }

    @Test("The glance uses the part of the day, and a pause asks for nothing")
    func glance() {
        let open = day(.weighIn, goals(0.5), slot: .morning)
        #expect(open.next(at: Date(timeIntervalSince1970: 50)).action == .weighIn)
        #expect(open.next(at: Date(timeIntervalSince1970: 100)).action == .eat)
        let paused = day(.weighIn, goals(0.5), slot: .morning, paused: true)
        #expect(paused.next(at: Date(timeIntervalSince1970: 50)).headline == "Your routine is paused.")
    }
}
