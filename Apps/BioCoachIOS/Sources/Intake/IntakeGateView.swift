import BioCoachPersistence
import SwiftUI

struct IntakeGateView<Content: View>: View {
    private let profileID: String
    private let store: IntakeDraftStore
    private let healthStore: HealthStore?
    private let requiresSourceSetup: Bool
    private let content: (StarterWeek?) -> Content
    private let starterWeekRepository: any StarterWeekRepositoryProtocol
    private let initialAnswers: [IntakeQuestion: String]
    private let isOffline: Bool
    private let startsWithLoadError: Bool
    @State private var draft: IntakeDraft?
    @State private var didContinue = false
    @State private var loadFailed = false
    @State private var sourceStateLoaded = false
    @State private var unavailableInsightsMessage: String?
    @State private var starterWeek: StarterWeek?
    @State private var starterWeekSaveFailed = false

    init(
        profileID: String,
        store: IntakeDraftStore,
        healthStore: HealthStore? = nil,
        requiresSourceSetup: Bool = false,
        starterWeekRepository: any StarterWeekRepositoryProtocol = FileStarterWeekRepository.local,
        initialAnswers: [IntakeQuestion: String] = [:],
        isOffline: Bool = false,
        startsWithLoadError: Bool = false,
        @ViewBuilder content: @escaping (StarterWeek?) -> Content
    ) {
        self.profileID = profileID
        self.store = store
        self.healthStore = healthStore
        self.requiresSourceSetup = requiresSourceSetup
        self.starterWeekRepository = starterWeekRepository
        self.initialAnswers = initialAnswers
        self.isOffline = isOffline
        self.startsWithLoadError = startsWithLoadError
        self.content = content
    }

    var body: some View {
        Group {
            if didContinue || draft?.hasContinued == true {
                content(starterWeek)
            } else if requiresSourceSetup, !sourceStateLoaded {
                ProgressView("Checking connected sources")
            } else if requiresSourceSetup, unavailableInsightsMessage == nil, hasMissingSources {
                if let healthStore {
                    IntakeSourceSetupView(
                        healthStore: healthStore,
                        appleHealthMissing: !healthStore.authStatus.canQueryHealthData
                            || !healthStore.isConnected(.appleHealth),
                        fitatuMissing: !healthStore.isConnected(.fitatu)
                    ) {
                        unavailableInsightsMessage = missingInsightsMessage(for: healthStore)
                    }
                }
            } else if let draft {
                IntakeView(
                    draft: draft,
                    profileID: profileID,
                    store: store,
                    isOffline: isOffline,
                    unavailableInsightsMessage: unavailableInsightsMessage,
                    continuationFailed: $starterWeekSaveFailed
                ) { completedDraft in
                    saveStarterWeek(from: completedDraft)
                }
            } else if loadFailed {
                ContentUnavailableView {
                    Label("Intake is unavailable", systemImage: "arrow.clockwise")
                        .accessibilityIdentifier(AccessibilityID.intakeTitle)
                } description: {
                    Text("Your saved answers are still on this device. Try loading them again.")
                } actions: {
                    Button("Try Again") { loadDraft(isRetry: true) }
                        .accessibilityIdentifier(AccessibilityID.intakeRetryButton)
                }
            } else {
                ProgressView("Loading your saved answers")
            }
        }
        .task {
            if requiresSourceSetup, let healthStore {
                await healthStore.loadOnAppear()
                sourceStateLoaded = true
            } else {
                sourceStateLoaded = true
            }
            loadDraft()
        }
    }

    private var hasMissingSources: Bool {
        guard let healthStore else { return false }
        return !healthStore.authStatus.canQueryHealthData
            || !healthStore.isConnected(.appleHealth)
            || !healthStore.isConnected(.fitatu)
    }

    private func missingInsightsMessage(for healthStore: HealthStore) -> String {
        var unavailable: [String] = []
        if !healthStore.authStatus.canQueryHealthData || !healthStore.isConnected(.appleHealth) {
            unavailable.append("steps, activity, sleep, and heart")
        }
        if !healthStore.isConnected(.fitatu) {
            unavailable.append("Fitatu nutrition")
        }
        let insights = unavailable.joined(separator: " and ")
        return "Unavailable until connected: \(insights). "
            + "Manual answers and core tracking still work; connect sources later in Health."
    }

    private func loadDraft(isRetry: Bool = false) {
        Task {
            do {
                if startsWithLoadError, !isRetry {
                    loadFailed = true
                    return
                }
                for (question, answer) in initialAnswers {
                    try await store.save(answer, for: question, profileID: profileID)
                }
                draft = try await store.load(profileID: profileID)
                if draft?.hasContinued == true {
                    starterWeek = try await starterWeekRepository.load(profileID: profileID)
                    if starterWeek == nil, let draft, draft.isComplete {
                        let generated = try StarterWeekGenerator().generate(answers: draft.answers)
                        try await starterWeekRepository.save(generated, profileID: profileID)
                        starterWeek = generated
                    }
                }
                loadFailed = false
            } catch {
                loadFailed = true
            }
        }
    }

    private func saveStarterWeek(from completedDraft: IntakeDraft) {
        Task {
            do {
                starterWeekSaveFailed = false
                let generated = try StarterWeekGenerator().generate(answers: completedDraft.answers)
                try await starterWeekRepository.save(generated, profileID: profileID)
                try await store.complete(profileID: profileID)
                starterWeek = generated
                starterWeekSaveFailed = false
                didContinue = true
            } catch {
                starterWeekSaveFailed = true
            }
        }
    }
}
