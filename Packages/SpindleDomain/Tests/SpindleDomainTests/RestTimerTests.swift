import Foundation
import SpindleDomain
import Testing

@Test func restTimerUsesDeadlineAndNeverGoesBelowZero() {
    let start = Date(timeIntervalSince1970: 1000)
    let timer = RestTimer.started(duration: 90, at: start)
    #expect(timer.remaining(at: start.addingTimeInterval(30)) == 60)
    #expect(timer.remaining(at: start.addingTimeInterval(120)) == 0)
    #expect(RestTimer.started(duration: -5, at: start).remaining(at: start) == 0)
    #expect(RestTimer.started(duration: .infinity, at: start).duration == 0)
}
