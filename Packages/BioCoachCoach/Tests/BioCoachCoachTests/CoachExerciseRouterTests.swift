import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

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

@Suite("Coach exercise routing")
struct CoachExerciseRouterTests {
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

    @Test("A failed exercise request falls back to an approved provider of another kind only")
    func exerciseFallback() async {
        let request = ExerciseGenerationRequest(stimulus: .pull, availableEquipment: ["Resistance band"])
        let proposal = ExerciseGenerationProposal(
            name: "Band row",
            primaryMuscle: "Back",
            secondaryMuscles: [],
            equipment: ["Resistance band"],
            cues: ["Pull elbow toward hip"],
            stimulus: .pull,
            loadType: .externalLoad,
            loadEntry: .perSide,
            loadIncrementKg: 1.25
        )
        func outcome(alternative: CoachBackendKind) async -> ExerciseGenerationOutcome {
            await CoachProviderRouter().generateExercise(
                request: request,
                selected: ExerciseRouterTestProvider(
                    backendKind: .byokOpenAI, proposal: proposal, shouldFail: true
                ),
                alternatives: [ExerciseRouterTestProvider(
                    backendKind: alternative, proposal: proposal, shouldFail: false
                )],
                policy: CoachRoutingPolicy(
                    estimatedMaximumCost: 0.01,
                    authorizations: [CoachBackendKind.byokOpenAI, .byokGemini].map { kind in
                        CoachProviderAuthorization(
                            backendKind: kind,
                            allowedCategories: [.trainingContext],
                            maximumRequestCost: 0.02,
                            approvedAsFallback: true
                        )
                    }
                )
            )
        }
        #expect(await outcome(alternative: .byokGemini).backendKind == .byokGemini)
        #expect(await outcome(alternative: .byokOpenAI).proposal == nil)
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
}
