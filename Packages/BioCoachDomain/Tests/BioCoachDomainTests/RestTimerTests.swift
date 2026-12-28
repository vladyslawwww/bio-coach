import BioCoachDomain
import Foundation
import Testing

@Test func restTimerUsesDeadlineAndSupportsSkipAndRestart() {
    let start = Date(timeIntervalSince1970: 1000)
    let timer = RestTimer.started(duration: 90, at: start)
    #expect(timer.remaining(at: start.addingTimeInterval(30)) == 60)
    #expect(timer.remaining(at: start.addingTimeInterval(120)) == 0)
    #expect(timer.skipped().remaining(at: start) == 0)
    let restarted = timer.restarted(at: start.addingTimeInterval(40))
    #expect(restarted.remaining(at: start.addingTimeInterval(50)) == 80)
}
