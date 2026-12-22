import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Venue booking reopen persistence")
@MainActor
struct VenueBookingPersistenceTests {
    @Test("AC-1: awaiting and confirmed booking survive reopen by stable identity")
    func bookingStatusSurvivesReopenAndStaysSeparateFromCalendarHold() async throws {
        let fixture = try VenueBookingPersistenceFixture()
        defer { fixture.removeDirectory() }
        let identity = try VenueBookingIdentity(
            venueID: "venue-stable-id",
            activityID: "planned-gym-activity",
            membershipID: "membership-stable-id"
        )
        let source = try testURL("https://gym.example/access")
        let booking = try testURL("https://gym.example/book")
        let awaiting = try VenueBookingHandoff(
            identity: identity,
            sourceURL: source,
            bookingURL: booking,
            calendarHoldID: "event-hold-01"
        ).offering()
        let initialPreferences = TrainingVenuePreferences(venues: [
            TrainingVenueProfile(
                id: identity.venueID,
                name: "Gym",
                membershipDirectoryURLByMembershipID: [identity
                    .membershipID: "https://gym.example/access-directory"],
                bookingHandoffs: [awaiting]
            ),
        ])

        await fixture.save(initialPreferences)
        let reopenedAwaiting = await fixture.loadPreferences()
        let savedAwaiting = try #require(reopenedAwaiting.venues.first?.bookingHandoffs?.first)
        #expect(
            reopenedAwaiting.venues.first?.membershipDirectoryURLByMembershipID?[identity.membershipID]
                == "https://gym.example/access-directory"
        )
        #expect(savedAwaiting.identity.id == identity.id)
        #expect(savedAwaiting.status == .awaitingBooking)
        #expect(savedAwaiting.calendarHoldID == "event-hold-01")

        var confirmedPreferences = reopenedAwaiting
        confirmedPreferences.venues[0].bookingHandoffs?[0] = savedAwaiting.confirmingByUser()
        await fixture.save(confirmedPreferences)
        let reopenedConfirmed = await fixture.loadPreferences()
        let savedConfirmed = try #require(reopenedConfirmed.venues.first?.bookingHandoffs?.first)
        #expect(savedConfirmed.identity.id == identity.id)
        #expect(savedConfirmed.status == .confirmedByUser)
        #expect(savedConfirmed.calendarHoldID == "event-hold-01")
    }
}

@MainActor
private struct VenueBookingPersistenceFixture {
    let directory: URL
    let planFile: URL
    let fixedNow = Date(timeIntervalSince1970: 1_760_000_000)

    init() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-venue-booking-\(UUID().uuidString)")
        planFile = directory.appending(path: "training-plan.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func save(_ preferences: TrainingVenuePreferences) async {
        let coordinator = TrainingSessionCoordinator(
            planRepository: FileTrainingPlanRepository(file: planFile),
            now: { fixedNow }
        )
        await coordinator.updateVenuePreferences(preferences)
    }

    func loadPreferences() async -> TrainingVenuePreferences {
        let coordinator = TrainingSessionCoordinator(
            planRepository: FileTrainingPlanRepository(file: planFile),
            now: { fixedNow }
        )
        await coordinator.loadHistory()
        return coordinator.state.venuePreferences
    }

    func removeDirectory() {
        do {
            try FileManager.default.removeItem(at: directory)
        } catch {
            Issue.record("Temporary venue booking fixture cleanup failed: \(error)")
        }
    }
}

private func testURL(_ value: String) throws -> URL {
    try #require(URL(string: value))
}
