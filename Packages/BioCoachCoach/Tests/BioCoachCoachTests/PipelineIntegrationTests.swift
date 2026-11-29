import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import BioCoachTestSupport
import Foundation
import Testing

private struct StubCoachProvider: CoachProviderProtocol {
    let backendKind: CoachBackendKind = .macCompanionBridge

    func generateDailyBrief(request: CoachingBriefRequest) async throws -> CoachingBriefResponse {
        let topTrigger = request.findings.first?.triggerSummary ?? "Steady routine"
        return CoachingBriefResponse(
            headline: "Score \(request.scores.overall): \(topTrigger)",
            oneNextAction: "Do a 15-minute Minimum Viable Workout before 18:00.",
            explanation: request.userGoalNote
        )
    }
}

private func makeOverlappingDaySnapshots(baseDate: Date) throws -> [DailyHealthSnapshot] {
    let sharedWorkoutId = UUID()
    let set = try ExerciseSetLog(
        exerciseName: "Bulgarian Split Squat",
        loadKg: 24,
        reps: 10,
        rir: 2,
        mindMuscleConnection: 5,
        perceivedTension: 5
    )
    let workout = WorkoutSession(id: sharedWorkoutId, startedAt: baseDate, durationMinutes: 40, sets: [set])

    let watch = DailyHealthSnapshot(
        id: "2026-11-10",
        day: baseDate,
        steps: 9400,
        activeEnergyKcal: 610,
        sleep: SleepRecord(durationHours: 7.8, bedtimeHour24: 22.4),
        mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2),
        workouts: [workout]
    )
    let fitatu = DailyHealthSnapshot(
        id: "2026-11-10",
        day: baseDate,
        steps: 3000,
        activeEnergyKcal: 200,
        nutrition: DailyNutrition(
            caloriesKcal: 2400,
            proteinGrams: 170,
            carbsGrams: 250,
            fatGrams: 75,
            targetCaloriesKcal: 2400,
            targetProteinGrams: 165,
            source: .fitatuViaHealthKit
        ),
        workouts: [workout]
    )
    return [watch, fitatu]
}

@Suite("End-to-End Pipeline Integration & Privacy Properties")
struct PipelineIntegrationTests {
    @Test("AC-INT-1: Multi-source sync -> persistence -> scoring -> causality -> redacted coach brief")
    func fullLocalFirstPipelineEndToEnd() async throws {
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let rawSnapshots = try makeOverlappingDaySnapshots(baseDate: baseDate)

        let merged = HealthSnapshotMerger().merge(rawSnapshots)
        let repository = InMemoryHealthSnapshotRepository()
        for snapshot in merged {
            try await repository.upsert(snapshot)
        }

        let stored = try await repository.fetchAll()
        #expect(stored.count == 1)
        #expect(stored.first?.workouts.count == 1)
        #expect(stored.first?.nutrition?.proteinGrams == 170)

        let scores = PillarScoringEngine(dailyStepGoal: 8000, targetWorkoutsPerWeek: 1)
            .score(window: stored)
        #expect(scores.overall >= 90)

        let safeNote = PrivacyRedactor().redact("Goal note for user@private.dev: stay consistent")
        let request = CoachingBriefRequest(
            scores: scores,
            findings: [],
            gymROI: GymMembershipROI(monthlyFee: 200, currencyCode: "PLN", visitsInPeriod: 10),
            userGoalNote: safeNote
        )

        let brief = try await StubCoachProvider().generateDailyBrief(request: request)
        #expect(!brief.explanation.contains("user@private.dev"))
        #expect(brief.explanation.contains("[REDACTED_EMAIL]"))
        #expect(brief.headline.contains("Score \(scores.overall)"))
    }

    @Test("AC-COACH-1: PrivacyRedactor is idempotent and strips generated email strings")
    func privacyRedactorIdempotencyProperty() throws {
        let redactor = PrivacyRedactor()
        let domains = ["gmail.com", "biocoach.dev", "example.org", "work.io"]

        try checkProperty(
            "PrivacyRedactor idempotency and non-leakage",
            trials: 100,
            seed: 5150,
            generate: { rng in
                let user = "athlete\(rng.nextInt(in: 1 ... 9999))"
                let domain = domains[rng.nextInt(in: 0 ... (domains.count - 1))]
                return "Contact \(user)@\(domain) about sleep trend"
            },
            predicate: { input in
                let once = redactor.redact(input)
                let twice = redactor.redact(once)
                return once == twice
                    && !once.contains("@")
                    && once.contains("[REDACTED_EMAIL]")
            }
        )
    }

    @Test("AC-2: Distinct pre-1970 and subsecond planner blocks receive distinct IDs and both persist")
    func pre1970AndSubsecondPlannerBlocksPersistWithoutIdCollision() async throws {
        let planner = CalendarSlotPlanner()
        let repo = InMemoryPlannedActivityRepository()

        let dayA = try CalendarPlanRequest(targetDate: Date(timeIntervalSince1970: -86400 * 30))
        let dayB = try CalendarPlanRequest(targetDate: Date(timeIntervalSince1970: -86400 * 15))
        let preBlockA = try #require(planner.recommendGymSlot(request: dayA, busyWindows: []).block)
        let preBlockB = try #require(planner.recommendGymSlot(request: dayB, busyWindows: []).block)
        #expect(preBlockA.id != preBlockB.id)

        try await repo.save(preBlockA)
        try await repo.save(preBlockB)

        let base = Date(timeIntervalSince1970: 1_760_000_000)
        let req = try CalendarPlanRequest(
            targetDate: base,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 18.0,
            bufferMinutes: 0
        )
        let startA = planner.resolveLocalTime(hour: 9, minute: 0, on: base, timeZoneIdentifier: "UTC")
            .addingTimeInterval(0.25)
        let startB = planner.resolveLocalTime(hour: 11, minute: 0, on: base, timeZoneIdentifier: "UTC")
            .addingTimeInterval(0.75)
        let busyA = try [
            CalendarBusyWindow(
                id: "b1",
                calendarId: "work",
                startDate: planner.resolveLocalTime(hour: 8, minute: 0, on: base, timeZoneIdentifier: "UTC"),
                endDate: startA
            ),
        ]
        let busyB = try [
            CalendarBusyWindow(
                id: "b2",
                calendarId: "work",
                startDate: planner.resolveLocalTime(hour: 8, minute: 0, on: base, timeZoneIdentifier: "UTC"),
                endDate: startB
            ),
        ]
        let subA = try #require(planner.recommendGymSlot(request: req, busyWindows: busyA).block)
        let subB = try #require(planner.recommendGymSlot(request: req, busyWindows: busyB).block)
        #expect(subA.id != subB.id)

        try await repo.save(subA)
        try await repo.save(subB)
        #expect(try await repo.fetchAll().count == 4)
    }
}
