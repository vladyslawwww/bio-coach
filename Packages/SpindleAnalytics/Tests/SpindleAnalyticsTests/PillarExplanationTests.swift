import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Pillars in plain words")
struct PillarExplanationTests {
    private func rules(_ pillar: PillarKind, _ goal: PillarGoalThresholds) -> [String] {
        PillarExplanation(pillar, goal: goal).fills.map(\.rule)
    }

    @Test("What fills a pillar follows the person's own goals")
    func ownGoals() throws {
        let goal = try PillarGoalThresholds(
            dailyStepGoal: 9000,
            sleepHoursGoal: 7.5,
            proteinTargetRatio: 0.9,
            hydrationTargetRatio: 0.8,
            weeklyWorkoutTarget: 1,
            weeklyCheckInTarget: 3
        )
        #expect(rules(.food, goal).first == "90% of your target or more")
        #expect(rules(.food, goal).last == "80% of your goal or more")
        #expect(rules(.movement, goal) == ["\(9000.formatted()) in a day", "30 minutes in a day"])
        #expect(rules(.strength, goal) == ["3 working sets", "1 session"])
        #expect(rules(.mind, goal) == ["one check-in", "3 check-ins"])
        #expect(rules(.sleep, goal).first == "7 h 30 min or more")
    }

    @Test(
        "Each pillar has a study, rules and two answers, and Clew gets all of it",
        arguments: PillarKind.allCases
    )
    func complete(pillar: PillarKind) {
        let page = PillarExplanation(pillar, goal: .standard)
        #expect(page.study?.host() == "pubmed.ncbi.nlm.nih.gov")
        #expect(page.fills.count >= 2)
        #expect(page.answers.count == 2)
        for part in [page.what, page.why] + page.fills.map(\.rule) + page.answers.map(\.answer) {
            #expect(page.text.contains(part))
        }
    }
}
