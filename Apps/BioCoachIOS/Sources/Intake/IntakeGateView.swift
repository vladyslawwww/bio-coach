import BioCoachPersistence
import SwiftUI

struct IntakeGateView<Content: View>: View {
    let profileID: String
    let store: IntakeDraftStore
    let healthStore: HealthStore?
    let requiresSourceSetup: Bool
    let content: (StarterWeek?) -> Content
    let starterWeekRepository: any StarterWeekRepositoryProtocol
    let initialAnswers: [IntakeQuestion: String]
    let isOffline: Bool
    let startsWithLoadError: Bool
    @State var draft: IntakeDraft?
    @State var didContinue = false
    @State var loadFailed = false
    @State var sourceStateLoaded = false
    @State var unavailableInsightsMessage: String?
    @State var starterWeek: StarterWeek?
    @State var starterWeekSaveFailed = false

    enum Presentation {
        case content
        case checkingSources
        case sourceSetup(HealthStore?)
        case intake(IntakeDraft)
        case loadError
        case loading
    }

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
            switch presentation {
            case .content:
                content(starterWeek)
            case .checkingSources:
                ProgressView("Checking connected sources")
            case let .sourceSetup(healthStore):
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
            case let .intake(draft):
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
            case .loadError:
                ContentUnavailableView {
                    Label("Intake is unavailable", systemImage: "arrow.clockwise")
                        .accessibilityIdentifier(AccessibilityID.intakeTitle)
                } description: {
                    Text("Your saved answers are still on this device. Try loading them again.")
                } actions: {
                    Button("Try Again") { loadDraft(isRetry: true) }
                        .accessibilityIdentifier(AccessibilityID.intakeRetryButton)
                }
            case .loading:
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

    private var presentation: Presentation {
        if didContinue || draft?.hasContinued == true {
            return .content
        }
        if requiresSourceSetup, !sourceStateLoaded {
            return .checkingSources
        }
        if requiresSourceSetup, unavailableInsightsMessage == nil, hasMissingSources {
            return .sourceSetup(healthStore)
        }
        if let draft {
            return .intake(draft)
        }
        if loadFailed {
            return .loadError
        }
        return .loading
    }
}
