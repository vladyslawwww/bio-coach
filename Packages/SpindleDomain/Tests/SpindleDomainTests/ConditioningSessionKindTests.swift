import Foundation
import SpindleDomain
import Testing

@Suite("Cardio sessions")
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

    @Test("A run or a ride makes a training day, a walk does not", arguments: [
        ("Running", true), ("Zone 2 ride", true), ("Hip Mobility", false), ("Dog walk", false),
        ("Spacer", false), ("Ходьба", false), ("Прогулянка", false),
    ])
    func isTraining(activity: String, expected: Bool) throws {
        let session = try ConditioningSession(
            activity: activity, startedAt: Date(timeIntervalSince1970: 0), durationSeconds: 600
        )
        #expect(session.isTraining == expected)
    }

    @Test("There is a pace only when some distance was covered")
    func pace() throws {
        func pace(_ meters: Double?) throws -> Double? {
            try ConditioningSession(
                activity: "Run",
                startedAt: Date(timeIntervalSince1970: 0),
                durationSeconds: 600,
                distanceMeters: meters
            ).paceSecondsPerKilometer
        }
        #expect(try pace(2000) == 300)
        #expect(try pace(0) == nil)
        #expect(try pace(nil) == nil)
    }
}
