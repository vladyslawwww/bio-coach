import Foundation
import SpindleDomain
import Testing

@Suite("Which sessions count as cardio")
struct ConditioningSessionKindTests {
    @Test("Mobility and rehab are logged without counting as cardio", arguments: [
        ("Running", true), ("Zone 2 ride", true), ("Hip Mobility", false), ("stretching", false),
        ("Flexibility", false), ("Knee rehab", false), ("Physio", false), ("Foam rolling", false),
    ])
    func isCardio(activity: String, expected: Bool) throws {
        let session = try ConditioningSession(
            activity: activity, startedAt: Date(timeIntervalSince1970: 0), durationSeconds: 600
        )
        #expect(session.isCardio == expected)
    }
}
