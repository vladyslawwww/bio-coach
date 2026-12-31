import BioCoachDomain
import Foundation
import Testing

@Suite("Gym membership ROI")
struct GymMembershipROITests {
    private func session(
        day: TimeInterval,
        exercise: String = "Back Squat",
        loadKg: Double = 100,
        isMVS: Bool = false,
        isGymVisit: Bool = true
    ) throws -> WorkoutSession {
        let set = try ExerciseSetLog(
            exerciseName: exercise,
            loadKg: loadKg,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        return WorkoutSession(
            startedAt: Date(timeIntervalSince1970: day),
            durationMinutes: 45,
            sets: [set],
            isMinimumViableSession: isMVS,
            isGymVisit: isGymVisit
        )
    }

    @Test("AC-2: gym ROI uses half-open interval [start, end) so next-month midnight is excluded")
    func gymROICountsHalfOpenMonthPeriod() throws {
        let monthStart = Date(timeIntervalSince1970: 1_759_276_800)
        let nextMonthStart = Date(timeIntervalSince1970: 1_761_955_200)
        let currentMonth = DateInterval(start: monthStart, end: nextMonthStart)
        let nextMonth = DateInterval(start: nextMonthStart, duration: 30 * 86400)

        let sessions = try [
            session(day: monthStart.timeIntervalSince1970 - 1),
            session(day: monthStart.timeIntervalSince1970),
            session(day: nextMonthStart.timeIntervalSince1970 - 1, exercise: "Bench Press", loadKg: 70),
            session(day: nextMonthStart.timeIntervalSince1970, exercise: "Deadlift", loadKg: 120),
        ]

        let currentROI = GymMembershipROI.from(
            sessions: sessions,
            monthlyFee: 120,
            currencyCode: "PLN",
            period: currentMonth
        )
        let nextROI = GymMembershipROI.from(
            sessions: sessions,
            monthlyFee: 120,
            currencyCode: "PLN",
            period: nextMonth
        )

        #expect(currentROI.visitsInPeriod == 2)
        #expect(currentROI.costPerVisit == 60)
        #expect(nextROI.visitsInPeriod == 1)
        #expect(nextROI.costPerVisit == 120)
    }

    @Test("AC-2: zero visits keeps cost per visit undefined")
    func gymROIWithoutVisits() {
        let period = DateInterval(start: Date(timeIntervalSince1970: 1_759_459_200), duration: 86400)
        let roi = GymMembershipROI.from(
            sessions: [],
            monthlyFee: 120,
            currencyCode: "PLN",
            period: period
        )

        #expect(roi.visitsInPeriod == 0)
        #expect(roi.costPerVisit == nil)
    }

    @Test("AC-2: home MVS contributes zero gym visits while gym MVS contributes one")
    func gymROICountsOnlyGymVisitsAndExcludesHomeMVS() throws {
        let start = Date(timeIntervalSince1970: 1_759_276_800)
        let period = DateInterval(start: start, duration: 30 * 86400)
        let homeMVS = try session(day: start.timeIntervalSince1970 + 3600, isMVS: true, isGymVisit: false)
        let gymMVS = try session(day: start.timeIntervalSince1970 + 7200, isMVS: true, isGymVisit: true)
        let homeFull = try session(day: start.timeIntervalSince1970 + 10800, isMVS: false, isGymVisit: false)
        let gymFull = try session(day: start.timeIntervalSince1970 + 14400, isMVS: false, isGymVisit: true)

        let homeOnlyROI = GymMembershipROI.from(
            sessions: [homeMVS], monthlyFee: 120, currencyCode: "PLN", period: period
        )
        #expect(homeOnlyROI.visitsInPeriod == 0)
        #expect(homeOnlyROI.costPerVisit == nil)

        let mvsMixROI = GymMembershipROI.from(
            sessions: [homeMVS, gymMVS], monthlyFee: 120, currencyCode: "PLN", period: period
        )
        #expect(mvsMixROI.visitsInPeriod == 1)
        #expect(mvsMixROI.costPerVisit == 120)

        let mixedROI = GymMembershipROI.from(
            sessions: [homeMVS, gymMVS, homeFull, gymFull],
            monthlyFee: 120,
            currencyCode: "PLN",
            period: period
        )
        #expect(mixedROI.visitsInPeriod == 2)
        #expect(mixedROI.costPerVisit == 60)
    }

    @Test("AC-2: legacy WorkoutSession JSON without isGymVisit decodes as a gym visit")
    func legacyWorkoutSessionJSONDefaultsGymVisitToTrue() throws {
        let json = """
        {
          "id": "00000000-0000-0000-0000-000000000042",
          "startedAt": 1760000000,
          "durationMinutes": 30,
          "sets": [],
          "isMinimumViableSession": true,
          "source": "manualEntry"
        }
        """
        let decoded = try JSONDecoder().decode(WorkoutSession.self, from: Data(json.utf8))
        #expect(decoded.isGymVisit)
        #expect(decoded.isMinimumViableSession)
        #expect(!decoded.isShortened)
    }

    @Test("AC-1: only confirmed eligible visits count toward the matching membership")
    func configurableMembershipROIUsesConfirmedEligibility() throws {
        let start = Date(timeIntervalSince1970: 1_759_276_800)
        let period = DateInterval(start: start, duration: 30 * 86400)
        let set = try ExerciseSetLog(
            exerciseName: "Goblet Squat",
            loadKg: 24,
            reps: 10,
            rir: 3,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let gymA = WorkoutSession(
            startedAt: start,
            durationMinutes: 30,
            sets: [set],
            isGymVisit: true,
            venueID: "venue-a",
            confirmedEligibleMembershipIDs: ["membership-a"]
        )
        let gymB = WorkoutSession(
            startedAt: start.addingTimeInterval(120),
            durationMinutes: 30,
            sets: [set],
            isGymVisit: true,
            venueID: "venue-b",
            confirmedEligibleMembershipIDs: ["membership-b"]
        )
        let uncertain = WorkoutSession(
            startedAt: start.addingTimeInterval(180),
            durationMinutes: 30,
            sets: [set],
            isGymVisit: true,
            venueID: "venue-a"
        )
        let membership = GymMembershipProfile(
            id: "membership-a",
            name: "Membership A",
            monthlyFee: 120,
            currencyCode: "PLN"
        )

        let roi = GymMembershipROI.from(
            sessions: [gymA, gymB, uncertain], membership: membership, period: period
        )

        #expect(roi.visitsInPeriod == 1)
        #expect(roi.costPerVisit == 120)
    }

    @Test("A confirmed visit at the exact end of a membership period belongs to the next period")
    func membershipROICountsVisitsInHalfOpenPeriod() {
        let start = Date(timeIntervalSince1970: 1_759_276_800)
        let period = DateInterval(start: start, duration: 30 * 86400)
        let membership = GymMembershipProfile(
            id: "membership-a",
            name: "Membership A",
            monthlyFee: 120,
            currencyCode: "PLN"
        )
        let nextPeriod = WorkoutSession(
            startedAt: period.end,
            durationMinutes: 30,
            sets: [],
            isGymVisit: true,
            venueID: "venue-a",
            confirmedEligibleMembershipIDs: [membership.id]
        )
        let roi = GymMembershipROI.from(sessions: [nextPeriod], membership: membership, period: period)
        #expect(roi.visitsInPeriod == 0)
    }

    @Test("AC-1: trial selection never changes configured default venue")
    func optionalVenueTrialPreservesDefaultVenue() throws {
        let preferences = TrainingVenuePreferences(
            memberships: [
                GymMembershipProfile(id: "member-a", name: "A", monthlyFee: 100, currencyCode: "PLN"),
                GymMembershipProfile(id: "member-b", name: "B", monthlyFee: 80, currencyCode: "PLN"),
            ],
            venues: [
                TrainingVenueProfile(
                    id: "usual",
                    name: "Usual",
                    equipment: ["rack"],
                    equipmentCategory: .gym,
                    eligibilityByMembershipID: ["member-a": .eligible]
                ),
                TrainingVenueProfile(
                    id: "trial",
                    name: "Trial",
                    equipment: ["cables"],
                    equipmentCategory: .bands,
                    eligibilityByMembershipID: ["member-a": .uncertain]
                ),
            ],
            defaultMembershipID: "member-a",
            defaultVenueID: "usual",
            explorationFrequencySessions: 4,
            suggestsTrials: true,
            adaptsToVenueEquipment: true
        )

        let trial = try #require(preferences.optionalTrialVenue(afterCompletedSessions: 4))

        #expect(trial.id == "trial")
        #expect(preferences.defaultVenueID == "usual")
        #expect(trial.equipmentCategory == .bands)
        #expect(preferences.venues.first(where: { $0.id == trial.id })?
            .eligibilityByMembershipID["member-a"] == .uncertain)
    }

    @Test("AC-1: trial exploration stays disabled when its frequency is zero")
    func zeroTrialFrequencyDisablesExploration() {
        let preferences = TrainingVenuePreferences(
            venues: [
                TrainingVenueProfile(id: "usual", name: "Usual"),
                TrainingVenueProfile(id: "trial", name: "Trial"),
            ],
            defaultVenueID: "usual",
            explorationFrequencySessions: 0,
            suggestsTrials: true
        )

        #expect(preferences.optionalTrialVenue(afterCompletedSessions: 4) == nil)
    }

    @Test("Trials need a default venue that still exists, and never suggest that venue")
    func trialNeedsExistingDefaultVenue() {
        func trial(defaultVenueID: String, venueIDs: [String]) -> String? {
            TrainingVenuePreferences(
                venues: venueIDs.map { TrainingVenueProfile(id: $0, name: $0) },
                defaultVenueID: defaultVenueID,
                explorationFrequencySessions: 2,
                suggestsTrials: true
            ).optionalTrialVenue(afterCompletedSessions: 2)?.id
        }
        #expect(trial(defaultVenueID: "usual", venueIDs: ["usual", "trial"]) == "trial")
        #expect(trial(defaultVenueID: "removed", venueIDs: ["usual", "trial"]) == nil)
        #expect(trial(defaultVenueID: "usual", venueIDs: ["usual"]) == nil)
    }
}
