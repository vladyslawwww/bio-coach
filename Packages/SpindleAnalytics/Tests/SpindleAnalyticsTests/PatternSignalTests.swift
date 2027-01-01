import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Patterns offered by Coach")
struct PatternSignalTests {
    private let now = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("AC-2: the first pattern found is offered with its numbers, below urgent signals")
    func offersPattern() {
        func finding(_ id: String) -> CorrelationFinding {
            CorrelationFinding(
                id: id,
                triggerSummary: "Bedtime after 23:00",
                outcomeSummary: "You trained less",
                effectDelta: 0.4,
                sampleSize: 12,
                actionableNudge: "Wind down earlier."
            )
        }
        let signals = ProactiveCoachEngine.signals(
            sessions: [],
            snapshots: [],
            plans: [],
            busyWindows: [],
            patterns: [finding("late"), finding("stress")],
            now: now
        )
        #expect(signals.map(\.id) == ["pattern-late"])
        #expect(signals.first?.detail == "You trained less over 12 days.")
        #expect(signals.allSatisfy { $0.priority < 80 })
        #expect(ProactiveCoachEngine.signals(
            sessions: [], snapshots: [], plans: [], busyWindows: [], now: now
        ).isEmpty)
    }
}
