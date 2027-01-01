import Foundation
import SpindleDomain
import Testing

@Suite("What widgets, notifications and watch faces know about a day")
struct TodayGlanceTests {
    private let midnight = Date(timeIntervalSince1970: 86400)

    private func step(_ id: String, _ slot: RoutineSlot) -> TodayGlance.Step {
        .init(
            id: id,
            title: id,
            detail: "",
            kind: .eveningCloseout,
            slot: slot,
            finishesWithTap: true
        )
    }

    private func glance(goals: [TodayGlance.Goal] = []) -> TodayGlance {
        TodayGlance(
            dayID: "1970-01-02",
            isPaused: false,
            steps: [step("a", .morning), step("b", .evening), step("c", .evening)],
            goals: goals,
            water: .init(loggedMillilitres: 0, routine: .standard),
            slotStarts: [
                .init(slot: .evening, date: midnight),
                .init(slot: .morning, date: midnight + 5 * 3600),
                .init(slot: .evening, date: midnight + 18 * 3600),
            ]
        )
    }

    @Test("Only the steps of the current part of the day are listed")
    func stepsFollowTheClock() {
        let day = glance()
        #expect(day.steps(at: midnight - 1).isEmpty)
        #expect(day.steps(at: midnight).map(\.id) == ["b", "c"])
        #expect(day.steps(at: midnight + 5 * 3600 - 1).map(\.id) == ["b", "c"])
        #expect(day.steps(at: midnight + 5 * 3600).map(\.id) == ["a"])
        #expect(day.steps(at: midnight + 18 * 3600).map(\.id) == ["b", "c"])
    }

    @Test("A goal counts as met only when it is full")
    func goalsMet() {
        let day = glance(goals: [
            .init(pillar: .food, progress: 1, reading: ""),
            .init(pillar: .movement, progress: 0.99, reading: ""),
            .init(pillar: .strength, progress: nil, reading: ""),
        ])
        #expect(day.goalsMet == 1)
        #expect(day.goalsInUse == 2)
        #expect(!day.isCovered)
    }

    @Test("A day is covered when every goal is met, and never before there are goals")
    func covered() {
        #expect(glance(goals: [.init(pillar: .food, progress: 1, reading: "")]).isCovered)
        #expect(glance(goals: [
            .init(pillar: .food, progress: 1, reading: ""),
            .init(pillar: .sleep, progress: nil, reading: ""),
        ]).isCovered)
        #expect(!glance().isCovered)
    }

    @Test("Bottles left round up, and never go below none", arguments: [
        (0, 2, 0.0), (1, 2, 1.0 / 1500), (750, 1, 0.5), (751, 1, 751.0 / 1500),
        (1499, 1, 1499.0 / 1500), (1500, 0, 1.0), (4000, 0, 1.0),
    ])
    func bottles(logged: Int, left: Int, progress: Double) {
        let water = TodayGlance.Water(loggedMillilitres: logged, routine: .standard)
        #expect(water.bottlesLeft == left)
        #expect(water.progress == progress)
    }

    @Test("A hydration step stays until the water goal is met")
    func hydrationStep() {
        let water = TodayGlance.Step(
            id: "water", title: "", detail: "", kind: .hydrationTarget, slot: .daytime, finishesWithTap: true
        )
        let day = TodayGlance(
            dayID: "1970-01-02",
            isPaused: false,
            steps: [water, step("a", .daytime)],
            goals: [],
            water: .init(loggedMillilitres: 0, routine: .standard),
            slotStarts: []
        )
        let once = day.applying(.finishStep(id: "water", dayID: "1970-01-02"))
        #expect(once.steps.map(\.id) == ["water", "a"])
        #expect(once.water.loggedMillilitres == 750)
        let twice = once.applying(.logBottle)
        #expect(twice.steps.map(\.id) == ["a"])
        #expect(twice.water.loggedMillilitres == 1500)
        #expect(twice.applying(.finishStep(id: "a", dayID: "1970-01-02")).steps.isEmpty)
        #expect(twice.applying(.finishStep(id: "a", dayID: "1970-01-03")) == twice)
    }

    @Test("A finished step settles the goal it moves on, and no other", arguments: [
        (RoutineItemKind.workoutOrMVS, [NextAction.checkIn]),
        (.moodEnergyCheckIn, [.train]),
        (.eveningCloseout, []),
        (.weighIn, [.train, .checkIn]),
    ])
    func finishedStepSettlesGoal(kind: RoutineItemKind, left: [NextAction]) {
        let day = TodayGlance(
            dayID: "1970-01-02",
            isPaused: false,
            steps: [.init(id: "x", title: "", detail: "", kind: kind, slot: .daytime, finishesWithTap: true)],
            goals: [
                .init(pillar: .strength, progress: 0.5, reading: "", next: .train),
                .init(pillar: .mind, progress: 0.5, reading: "", next: .checkIn),
            ],
            water: .init(loggedMillilitres: 0, routine: .standard),
            slotStarts: []
        )
        let after = day.applying(.finishStep(id: "x", dayID: "1970-01-02"))
        #expect(after.goals.compactMap(\.next) == left)
    }

    @Test("Every link opens the screen it was made for")
    func links() throws {
        for link in SpindleLink.allCases {
            #expect(try SpindleLink(url: #require(link.url)) == link)
        }
        #expect(try SpindleLink(url: #require(URL(string: "https://training"))) == nil)
        #expect(try SpindleLink(url: #require(URL(string: "spindle://elsewhere"))) == nil)
        #expect(try SpindleLink(url: #require(URL(string: "spindle:training"))) == nil)
    }

    @Test("Steps that need a value open their screen, the rest finish with a tap")
    func stepKinds() {
        let tapped = RoutineItemKind.allCases.filter(\.needsNoInput)
        #expect(Set(tapped) == [
            .morningSupplements, .eveningSupplements, .hydrationTarget, .eveningCloseout,
        ])
        #expect(RoutineItemKind.morningSupplements.supplementSlots == [.morning, .withMeal])
        #expect(RoutineItemKind.eveningSupplements.supplementSlots == [.evening])
        #expect(RoutineItemKind.weighIn.supplementSlots.isEmpty)
        #expect(RoutineItemKind.weighIn.link == .body)
        #expect(RoutineItemKind.workoutOrMVS.link == .training)
    }
}
