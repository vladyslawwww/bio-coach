import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Patterns offered by Clew")
struct PatternSignalTests {
    private let now = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("AC-2: the first pattern found is offered with its numbers, below urgent signals")
    func offersPattern() {
        func finding(_ id: String) -> CorrelationFinding {
            CorrelationFinding(
                id: id,
                title: "Sleep and energy",
                detail: "Energy averaged 3.9 of 5 after nights over 7 h.",
                daysCompared: 40,
                difference: 0.8
            )
        }
        let signals = ProactiveClewEngine.signals(
            sessions: [],
            snapshots: [],
            plans: [],
            busyWindows: [],
            patterns: [finding("late"), finding("stress")],
            now: now
        )
        #expect(signals.map(\.id) == ["pattern-late"])
        #expect(signals.first?.detail == "Energy averaged 3.9 of 5 after nights over 7 h. "
            + "40 days compared. It is a link, not proof of a cause.")
        #expect(signals.allSatisfy { $0.priority < 80 })
        #expect(ProactiveClewEngine.signals(
            sessions: [], snapshots: [], plans: [], busyWindows: [], now: now
        ).isEmpty)
    }
}
