import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

private struct RouterTestProvider: CoachProviderProtocol {
    let backendKind: CoachBackendKind
    let shouldFail: Bool
    let dataCategories: Set<CoachDataCategory>

    init(
        backendKind: CoachBackendKind,
        shouldFail: Bool,
        dataCategories: Set<CoachDataCategory> = [.scoreBands]
    ) {
        self.backendKind = backendKind
        self.shouldFail = shouldFail
        self.dataCategories = dataCategories
    }

    func generateDailyBrief(request: CoachingBriefRequest) async throws -> CoachingBriefResponse {
        if shouldFail {
            throw BYOKCoachError.requestFailed
        }
        return CoachingBriefResponse(
            headline: "Provider brief",
            oneNextAction: "Take a walk",
            explanation: "A small action fits today."
        )
    }
}

private struct ExerciseRouterTestProvider: ExerciseGenerationProviderProtocol {
    let backendKind: CoachBackendKind
    let proposal: ExerciseGenerationProposal
    let shouldFail: Bool

    var exerciseDataCategories: Set<CoachDataCategory> {
        [.trainingContext]
    }

    func generateExercise(request: ExerciseGenerationRequest) async throws -> ExerciseGenerationProposal {
        if shouldFail {
            throw BYOKCoachError.requestFailed
        }
        return proposal
    }
}

private func routeExercise(
    provider: ExerciseRouterTestProvider,
    request: ExerciseGenerationRequest,
    allowedCategories: Set<CoachDataCategory>
) async -> ExerciseGenerationOutcome {
    await CoachProviderRouter().generateExercise(
        request: request,
        selected: provider,
        alternatives: [],
        policy: CoachRoutingPolicy(
            estimatedMaximumCost: 0.01,
            authorizations: [CoachProviderAuthorization(
                backendKind: .byokOpenAI,
                allowedCategories: allowedCategories,
                maximumRequestCost: 0.02,
                approvedAsFallback: false
            )]
        )
    )
}

@Suite("Coach provider routing")
struct CoachProviderRouterTests {
    private let request = CoachingBriefRequest(
        scores: CoachPillarScores(physique: 40, longevity: 50, strength: 60, consistency: 70, readiness: 80),
        findings: [],
        gymROI: nil,
        userGoalNote: ""
    )

    @Test("AC-1 routes a failed selection only to a preapproved authorized provider within budget")
    func approvedFallbackAfterFailure() async {
        let selected = RouterTestProvider(backendKind: .byokOpenAI, shouldFail: true)
        let alternative = RouterTestProvider(backendKind: .byokGemini, shouldFail: false)
        let authorizations = [
            CoachProviderAuthorization(
                backendKind: .byokOpenAI,
                allowedCategories: [.scoreBands],
                maximumRequestCost: Decimal(2) / 100,
                approvedAsFallback: false
            ),
            CoachProviderAuthorization(
                backendKind: .byokGemini,
                allowedCategories: [.scoreBands],
                maximumRequestCost: Decimal(3) / 100,
                approvedAsFallback: true
            ),
        ]

        let outcome = await CoachProviderRouter().generateDailyBrief(
            request: request,
            selected: selected,
            alternatives: [alternative],
            policy: CoachRoutingPolicy(
                estimatedMaximumCost: Decimal(1) / 100,
                authorizations: authorizations
            )
        )

        #expect(outcome.backendKind == .byokGemini)
        #expect(outcome.response.oneNextAction == "Take a walk")
    }

    @Test("AC-1 uses local coaching when fallback authorization is revoked or over budget")
    func revokedOrOverBudgetFallsBackLocally() async {
        let selected = RouterTestProvider(backendKind: .byokOpenAI, shouldFail: true)
        let alternative = RouterTestProvider(backendKind: .byokGemini, shouldFail: false)
        let authorizations = [
            CoachProviderAuthorization(
                backendKind: .byokOpenAI,
                allowedCategories: [.scoreBands],
                maximumRequestCost: 1,
                approvedAsFallback: false
            ),
            CoachProviderAuthorization(
                backendKind: .byokGemini,
                allowedCategories: [.scoreBands],
                maximumRequestCost: Decimal(1) / 100,
                approvedAsFallback: true
            ).revoked(),
        ]

        let outcome = await CoachProviderRouter().generateDailyBrief(
            request: request,
            selected: selected,
            alternatives: [alternative],
            policy: CoachRoutingPolicy(
                estimatedMaximumCost: Decimal(2) / 100,
                authorizations: authorizations
            )
        )

        #expect(outcome.backendKind == nil)
        #expect(outcome.response.headline == "Make time for movement")
    }

    @Test("AC-1 keeps the request local when an approved fallback budget is too small")
    func fallbackBudgetDoesNotCoverRequest() async {
        let selected = RouterTestProvider(backendKind: .byokOpenAI, shouldFail: true)
        let alternative = RouterTestProvider(backendKind: .byokGemini, shouldFail: false)
        let authorizations = [
            CoachProviderAuthorization(
                backendKind: .byokOpenAI,
                allowedCategories: [.scoreBands],
                maximumRequestCost: 1,
                approvedAsFallback: false
            ),
            CoachProviderAuthorization(
                backendKind: .byokGemini,
                allowedCategories: [.scoreBands],
                maximumRequestCost: Decimal(1) / 100,
                approvedAsFallback: true
            ),
        ]

        let outcome = await CoachProviderRouter().generateDailyBrief(
            request: request,
            selected: selected,
            alternatives: [alternative],
            policy: CoachRoutingPolicy(
                estimatedMaximumCost: Decimal(2) / 100,
                authorizations: authorizations
            )
        )

        #expect(outcome.backendKind == nil)
        #expect(outcome.response.headline == "Make time for movement")
    }

    @Test("AC-1 refuses provider sharing beyond its approved categories")
    func categoryExpansionFallsBackLocally() async {
        let selected = RouterTestProvider(
            backendKind: .byokOpenAI,
            shouldFail: false,
            dataCategories: [.scoreBands, .progressPhotos]
        )
        let authorization = CoachProviderAuthorization(
            backendKind: .byokOpenAI,
            allowedCategories: [.scoreBands],
            maximumRequestCost: 1,
            approvedAsFallback: false
        )

        let outcome = await CoachProviderRouter().generateDailyBrief(
            request: request,
            selected: selected,
            alternatives: [],
            policy: CoachRoutingPolicy(
                estimatedMaximumCost: 0,
                authorizations: [authorization]
            )
        )

        #expect(outcome.backendKind == nil)
        #expect(outcome.response.headline == "Make time for movement")
    }

    @Test("AC-1: progress photos cannot be sent even when a grant lists them")
    func progressPhotoCategoryFallsBackLocally() async {
        let selected = RouterTestProvider(
            backendKind: .byokOpenAI,
            shouldFail: false,
            dataCategories: [.scoreBands, .progressPhotos]
        )
        let authorization = CoachProviderAuthorization(
            backendKind: .byokOpenAI,
            allowedCategories: [.scoreBands, .progressPhotos],
            maximumRequestCost: 1,
            approvedAsFallback: false
        )

        let outcome = await CoachProviderRouter().generateDailyBrief(
            request: request,
            selected: selected,
            alternatives: [],
            policy: CoachRoutingPolicy(estimatedMaximumCost: 0, authorizations: [authorization])
        )

        #expect(outcome.backendKind == nil)
        #expect(outcome.response.headline == "Make time for movement")
    }

    @Test("AC-1 generates only with training-context permission and rejects unsuitable provider output")
    func exerciseGenerationRequiresPermissionAndValidFit() async {
        let request = ExerciseGenerationRequest(stimulus: .pull, availableEquipment: ["Resistance band"])
        let proposal = ExerciseGenerationProposal(
            name: "Single-arm band row",
            primaryMuscle: "Back",
            secondaryMuscles: ["Biceps"],
            equipment: ["Resistance band"],
            cues: ["Pull elbow toward hip"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .perSide,
            loadIncrementKg: 1.25
        )
        let provider = ExerciseRouterTestProvider(
            backendKind: .byokOpenAI,
            proposal: proposal,
            shouldFail: false
        )
        let denied = await routeExercise(
            provider: provider,
            request: request,
            allowedCategories: [.scoreBands]
        )
        let allowed = await routeExercise(
            provider: provider,
            request: request,
            allowedCategories: [.trainingContext]
        )

        #expect(denied.proposal == nil)
        #expect(allowed.proposal == proposal)
        #expect(allowed.proposal?.isSuitable(for: request) == true)
    }

    @Test("AC-1 rejects unsuitable generated exercise proposals even with training-context permission")
    func exerciseGenerationRejectsUnsuitableOutput() async {
        let request = ExerciseGenerationRequest(stimulus: .pull, availableEquipment: ["Resistance band"])
        let unsuitableProvider = ExerciseRouterTestProvider(
            backendKind: .byokOpenAI,
            proposal: ExerciseGenerationProposal(
                name: "Barbell bench press",
                primaryMuscle: "Chest",
                secondaryMuscles: ["Triceps"],
                equipment: ["Barbell"],
                cues: ["Lower to chest"],
                stimulus: .push,
                loadType: .externalLoad,
                loadEntry: .total,
                loadIncrementKg: 2.5
            ),
            shouldFail: false
        )
        let unsuitable = await routeExercise(
            provider: unsuitableProvider,
            request: request,
            allowedCategories: [.trainingContext]
        )

        #expect(unsuitable.proposal == nil)
    }

    @Test("AC-1 demo verification honors preferred sources and omits unverified links")
    func verifiedDemoSourcePriority() async {
        let candidate = ExerciseDemoCandidate(
            exerciseName: "Single-arm band row",
            youtubeURL: "https://youtu.be/abc123",
            source: "Coach A"
        )
        let verifier = FixtureExerciseDemoVerifier(evidence: [
            .init(exerciseID: "row-1", source: "Coach A", youtubeURL: "https://youtu.be/abc123"),
            .init(exerciseID: "row-1", source: "Coach B", youtubeURL: "https://youtube.com/watch?v=other"),
        ])

        let preferred = await verifier.verifiedDemoURL(
            for: "row-1",
            candidates: [candidate],
            preferredSources: ["Coach B", "Coach A"]
        )
        let mismatched = await verifier.verifiedDemoURL(
            for: "different-exercise",
            candidates: [candidate],
            preferredSources: ["Coach A"]
        )

        #expect(preferred == "https://youtube.com/watch?v=other")
        #expect(mismatched == nil)
    }

    @Test("AC-1 stores revocable authorization independently for each provider")
    func authorizationPersistenceAndRevocation() async throws {
        let store = KeychainCoachAuthorizationStore(secrets: CoachTestSecretStore())
        let authorization = CoachProviderAuthorization(
            backendKind: .byokGemini,
            allowedCategories: [.scoreBands],
            maximumRequestCost: Decimal(3) / 100,
            approvedAsFallback: true
        )

        try await store.save(authorization)
        #expect(try await store.authorization(for: .byokGemini) == authorization)
        #expect(try await store.authorization(for: .byokOpenAI) == nil)
        try await store.revoke(for: .byokGemini)
        #expect(try await store.authorization(for: .byokGemini) == nil)
    }
}

@Suite("Coach provider routing boundaries")
struct CoachProviderRouterBoundaryTests {
    @Test("Zero estimated request cost is permitted by authorization")
    func zeroEstimatedCostIsAuthorized() async {
        let request = CoachingBriefRequest(
            scores: CoachPillarScores(
                physique: 40,
                longevity: 50,
                strength: 60,
                consistency: 70,
                readiness: 80
            ),
            findings: [],
            gymROI: nil,
            userGoalNote: ""
        )
        let provider = RouterTestProvider(backendKind: .byokGemini, shouldFail: false)
        let outcome = await CoachProviderRouter().generateDailyBrief(
            request: request,
            selected: provider,
            alternatives: [],
            policy: CoachRoutingPolicy(
                estimatedMaximumCost: 0,
                authorizations: [
                    CoachProviderAuthorization(
                        backendKind: .byokGemini,
                        allowedCategories: [.scoreBands],
                        maximumRequestCost: 0,
                        approvedAsFallback: false
                    ),
                ]
            )
        )
        #expect(outcome.backendKind == .byokGemini)
    }
}
