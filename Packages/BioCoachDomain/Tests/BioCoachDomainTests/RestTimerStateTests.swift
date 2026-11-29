import BioCoachDomain
import Foundation
import Testing

struct RestTimerStateTests {
    @Test
    func startSkipAndRestartAreDeterministic() {
        let now = Date(timeIntervalSince1970: 1_760_000_000)
        var timer = RestTimerState()

        timer.start(now: now, durationSeconds: 90)
        #expect(timer.isRunning)
        #expect(timer.deadline == now.addingTimeInterval(90))
        #expect(timer.remainingSeconds(now: now) == 90)

        timer.skip()
        #expect(!timer.isRunning)
        #expect(timer.deadline == nil)

        timer.start(now: now.addingTimeInterval(10), durationSeconds: 120)
        #expect(timer.remainingSeconds(now: now.addingTimeInterval(10)) == 120)
        timer.restart(now: now.addingTimeInterval(20))
        #expect(timer.deadline == now.addingTimeInterval(140))
    }

    @Test
    func timerClampsFinishedRemainingTimeToZero() {
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        let timer = RestTimerState(deadline: start.addingTimeInterval(30))

        #expect(timer.isFinished(now: start.addingTimeInterval(30)))
        #expect(timer.remainingSeconds(now: start.addingTimeInterval(31)) == 0)
        #expect(timer.isFinished(now: start.addingTimeInterval(31)))
    }
}
