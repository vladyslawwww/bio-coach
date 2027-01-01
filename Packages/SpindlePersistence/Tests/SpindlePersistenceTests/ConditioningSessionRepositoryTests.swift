import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

@Test("Conditioning corrections survive reopening and can be reversed independently")
func conditioningSessionsRoundTrip() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer {
        if FileManager.default.fileExists(atPath: directory.path) {
            do {
                try FileManager.default.removeItem(at: directory)
            } catch {
                Issue.record(error)
            }
        }
    }
    let file = directory.appending(path: "conditioning.json")
    let repository = ConditioningSessionRepository(file: file)
    let started = Date(timeIntervalSince1970: 1_798_600_000)
    let original = try ConditioningSession(
        activity: "Run",
        startedAt: started,
        durationSeconds: 1800,
        distanceMeters: 5000,
        heartRateZoneSeconds: [0, 1200, 600]
    )
    let corrected = try ConditioningSession(
        id: original.id,
        activity: "Run",
        startedAt: started,
        durationSeconds: 1800,
        distanceMeters: 6000
    )
    try await repository.save(original)
    try await repository.save(corrected)
    let reopened = ConditioningSessionRepository(file: file)
    #expect(try await reopened.sessions() == [corrected])
    #expect(corrected.paceSecondsPerKilometer == 300)
    #expect(try await reopened.remove(original.id) == corrected)
    #expect(try await repository.sessions().isEmpty)
    try await repository.save(corrected)
    #expect(try await reopened.sessions() == [corrected])
}

@Test("A zone breakdown cannot exceed the session duration")
func rejectsInconsistentConditioningZones() {
    #expect(throws: DomainValidationError.invalidConditioningSession) {
        try ConditioningSession(
            activity: "Ride",
            startedAt: Date(timeIntervalSince1970: 1_798_600_000),
            durationSeconds: 900,
            heartRateZoneSeconds: [600, 450]
        )
    }
}

@Test("A steady ride can have the same average and highest heart rate, but not a higher average")
func heartRateOrder() throws {
    func ride(average: Int, highest: Int) throws -> ConditioningSession {
        try ConditioningSession(
            activity: "Ride",
            startedAt: Date(timeIntervalSince1970: 1_798_600_000),
            durationSeconds: 900,
            averageHeartRateBPM: average,
            maxHeartRateBPM: highest
        )
    }
    #expect(try ride(average: 140, highest: 140).averageHeartRateBPM == 140)
    #expect(throws: DomainValidationError.invalidConditioningSession) {
        try ride(average: 141, highest: 140)
    }
}
