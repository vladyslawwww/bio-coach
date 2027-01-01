import Foundation
import SpindleDomain
import Testing

@Suite("The result someone wants")
struct BodyGoalTests {
    private func goal(
        _ measure: BodyGoal.Measure = .weight, from start: Double, to target: Double, pace: Double
    ) throws -> BodyGoal {
        try BodyGoal(
            measure: measure,
            start: start,
            startedOn: Date(timeIntervalSince1970: 0),
            target: target,
            pacePerWeek: pace
        )
    }

    @Test("The direction follows from the start")
    func direction() throws {
        #expect(try goal(from: 80, to: 75, pace: 0.5).changePerWeek == -0.5)
        #expect(try goal(from: 80, to: 82, pace: 0.2).changePerWeek == 0.2)
        #expect(try goal(.waist, from: 90, to: 90, pace: 0).changePerWeek == 0)
    }

    @Test("A target is reached from either side, and holding never ends")
    func arrival() throws {
        let loss = try goal(from: 80, to: 75, pace: 0.5)
        #expect(loss.hasArrived(at: 75))
        #expect(!loss.hasArrived(at: 75.1))
        let gain = try goal(from: 80, to: 82, pace: 0.2)
        #expect(gain.hasArrived(at: 82))
        #expect(!gain.hasArrived(at: 81.9))
        #expect(try !goal(from: 80, to: 80, pace: 0).hasArrived(at: 80))
    }

    @Test("A goal needs real numbers, a pace when something changes, and none when nothing does", arguments: [
        (80.0, 75.0, 0.0), (80, 80, 0.5), (80, 75, -0.5), (80, 75, .nan), (80, 75, 5.5), (0, 75, 0.5), (
            80,
            0,
            0.5
        ),
    ])
    func refused(start: Double, target: Double, pace: Double) {
        #expect(throws: DomainValidationError.invalidBodyGoal) {
            _ = try goal(from: start, to: target, pace: pace)
        }
    }
}
