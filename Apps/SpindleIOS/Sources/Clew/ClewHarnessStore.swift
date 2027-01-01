import Foundation
import SpindleAnalytics
import SpindleClew
import SpindleDomain
import SpindlePersistence
import SwiftUI

/// Drives the BYOK-only AI chat harness: provider/model/Keychain config, threads, memories, and proactive
/// signals.
@MainActor
final class ClewHarnessStore: ObservableObject {
    var chatVisible = false
    @Published var threads: [ClewChatThread] = []
    @Published var activeThreadID: UUID?
    @Published var memories: [ClewMemoryNote] = []
    @Published var trainingStyle: TrainingStylePreferences = .standard
    /// Training defaults stay read-only until the saved ones are known, so an edit cannot overwrite them.
    @Published var hasLoadedTrainingStyle = false
    /// Workouts and health data are read after launch, which can be later than the chat opens.
    @Published var hasLoadedRecords = false
    @Published var proactiveSignals: [ProactiveClewSignal] = []
    @Published var platform: BYOKPlatform
    @Published var model: String
    @Published var reasoningEffort: BYOKReasoningEffort
    @Published var discoveredModels: [BYOKModelDescriptor]
    @Published var connectionState: ClewConnectionState = .idle
    var connectionCheckID: UUID?
    @Published var lastCacheUsage: String?
    @Published var reasoningSummary = ""
    @Published var acceptsSteering = false
    var activeRunTask: Task<Void, Never>?
    var runPersistenceTask: Task<Void, any Error>?
    @Published var draftResponse = ""
    @Published var liveActivitySteps: [ClewLiveActivityStep] = []
    @Published var hasAPIKey = false
    @Published var isThinking = false
    @Published var errorMessage: String?
    @Published var pendingPromptDraft: String?
    /// The pattern a tapped notification was about.
    @Published var openedPatternID: String?
    @Published var proactiveAutoCheckIn: Bool

    let threadRepo: any ClewConversationRepositoryProtocol
    let memoryRepo: any ClewMemoryRepositoryProtocol
    let styleRepo: any TrainingStyleRepositoryProtocol
    let secrets: any SecretStoreProtocol
    let transport: any ClewHTTPTransport
    let agent: BYOKHarnessAgent
    var deletedThreadIDs: Set<UUID> = []
    var activeTurnThreadID: UUID?
    var lastProactiveDayID: String?
    var onTrainingStyleChanged: ((TrainingStylePreferences) -> Void)?

    private static let platformDefaultsKey = "spindle.harness.platform"
    private static let modelDefaultsKey = "spindle.harness.model"
    private static let effortDefaultsKey = "spindle.harness.reasoningEffort"
    private static let proactiveDefaultsKey = "spindle.harness.proactiveAutoCheckIn"
    static let lastProactiveDayDefaultsKey = "spindle.harness.lastProactiveDayID"

    init(
        threadRepo: (any ClewConversationRepositoryProtocol)? = nil,
        memoryRepo: (any ClewMemoryRepositoryProtocol)? = nil,
        styleRepo: (any TrainingStyleRepositoryProtocol)? = nil,
        secrets: any SecretStoreProtocol = KeychainSecretStore.shared,
        transport: any ClewHTTPTransport = BYOKHarnessURLSessionTransport()
    ) {
        self.threadRepo = threadRepo ?? FileClewConversationRepository.local
        self.memoryRepo = memoryRepo ?? FileClewMemoryRepository.local
        self.styleRepo = styleRepo ?? FileTrainingStyleRepository.local
        self.secrets = secrets
        self.transport = transport
        agent = BYOKHarnessAgent(transport: transport)

        let savedPlatform = UserDefaults.standard.string(forKey: Self.platformDefaultsKey)
            .flatMap(BYOKPlatform.init(rawValue:)) ?? .gemini
        let savedModel = UserDefaults.standard.string(forKey: Self.modelDefaultsKey)
            ?? BYOKHarnessConfig.defaultModel(for: savedPlatform)
        let savedEffort = UserDefaults.standard.string(forKey: Self.effortDefaultsKey)
            .flatMap(BYOKReasoningEffort.init(rawValue:)) ?? .auto
        platform = savedPlatform
        model = savedModel
        reasoningEffort = savedEffort
        discoveredModels = BYOKProviderDiagnostics.curatedCatalog(for: savedPlatform)
        proactiveAutoCheckIn = UserDefaults.standard.bool(forKey: Self.proactiveDefaultsKey)
        lastProactiveDayID = UserDefaults.standard.string(forKey: Self.lastProactiveDayDefaultsKey)
    }

    var activeThread: ClewChatThread? {
        threads.first { $0.id == activeThreadID } ?? threads.first
    }

    /// Reads what is saved on this device, without contacting the provider.
    func loadSavedState() async {
        do {
            trainingStyle = try await styleRepo.load() ?? .standard
            hasLoadedTrainingStyle = true
        } catch {
            errorMessage = "Could not load training defaults."
        }
        do {
            let saved = try await threadRepo.loadThreads()
            // A new chat is saved with its first message, so it is kept here until then.
            threads = threads.filter { $0.id == activeThreadID && $0.messages.isEmpty } + saved
            memories = try await memoryRepo.loadMemories()
            if activeThreadID == nil {
                activeThreadID = threads.first?.id
            }
        } catch {
            errorMessage = "Could not load chat history."
        }
        await refreshKeyStatus()
    }

    func load() async {
        await loadSavedState()
        if hasAPIKey, case .idle = connectionState {
            await testConnection()
        }
    }

    func selectPlatform(_ next: BYOKPlatform) async {
        connectionCheckID = nil
        lastCacheUsage = nil
        platform = next
        model = BYOKHarnessConfig.defaultModel(for: next)
        discoveredModels = BYOKProviderDiagnostics.curatedCatalog(for: next)
        connectionState = .idle
        UserDefaults.standard.set(next.rawValue, forKey: Self.platformDefaultsKey)
        UserDefaults.standard.set(model, forKey: Self.modelDefaultsKey)
        await refreshKeyStatus()
        if hasAPIKey {
            await testConnection()
        }
    }

    func saveModel(_ nextModel: String) {
        let trimmed = nextModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let selected = trimmed.isEmpty ? BYOKHarnessConfig.defaultModel(for: platform) : trimmed
        guard selected != model else { return }
        connectionCheckID = nil
        connectionState = .idle
        model = selected
        UserDefaults.standard.set(model, forKey: Self.modelDefaultsKey)
    }

    func saveReasoningEffort(_ effort: BYOKReasoningEffort) {
        guard reasoningEffort != effort else { return }
        connectionCheckID = nil
        connectionState = .idle
        reasoningEffort = effort
        UserDefaults.standard.set(effort.rawValue, forKey: Self.effortDefaultsKey)
    }

    func setProactiveAutoCheckIn(_ enabled: Bool) {
        proactiveAutoCheckIn = enabled
        UserDefaults.standard.set(enabled, forKey: Self.proactiveDefaultsKey)
    }
}
