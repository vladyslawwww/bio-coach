import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import Foundation
import SwiftUI

/// Drives the BYOK-only AI chat harness: provider/model/Keychain config, threads, and memories.
@MainActor
final class CoachHarnessStore: ObservableObject {
    @Published var threads: [CoachChatThread] = []
    @Published var activeThreadID: UUID?
    @Published var memories: [CoachMemoryNote] = []
    @Published var platform: BYOKPlatform
    @Published var model: String
    @Published var hasAPIKey = false
    @Published var isThinking = false
    @Published var errorMessage: String?

    let threadRepo: any CoachConversationRepositoryProtocol
    let memoryRepo: any CoachMemoryRepositoryProtocol
    let secrets: any SecretStoreProtocol
    let agent: BYOKHarnessAgent

    private static let platformDefaultsKey = "biocoach.harness.platform"
    private static let modelDefaultsKey = "biocoach.harness.model"

    init(
        threadRepo: (any CoachConversationRepositoryProtocol)? = nil,
        memoryRepo: (any CoachMemoryRepositoryProtocol)? = nil,
        secrets: any SecretStoreProtocol = KeychainSecretStore.shared,
        transport: any CoachHTTPTransport = BYOKHarnessURLSessionTransport()
    ) {
        self.threadRepo = threadRepo ?? FileCoachConversationRepository.local
        self.memoryRepo = memoryRepo ?? FileCoachMemoryRepository.local
        self.secrets = secrets
        agent = BYOKHarnessAgent(transport: transport)

        let savedPlatform = UserDefaults.standard.string(forKey: Self.platformDefaultsKey)
            .flatMap(BYOKPlatform.init(rawValue:)) ?? .openAI
        let savedModel = UserDefaults.standard.string(forKey: Self.modelDefaultsKey)
            ?? BYOKHarnessConfig.defaultModel(for: savedPlatform)
        platform = savedPlatform
        model = savedModel
    }

    var activeThread: CoachChatThread? {
        threads.first { $0.id == activeThreadID } ?? threads.first
    }

    func load() async {
        do {
            threads = try await threadRepo.loadThreads()
            memories = try await memoryRepo.loadMemories()
            if activeThreadID == nil {
                activeThreadID = threads.first?.id
            }
        } catch {
            errorMessage = "Could not load chat history."
        }
        await refreshKeyStatus()
    }

    func selectPlatform(_ next: BYOKPlatform) async {
        platform = next
        model = BYOKHarnessConfig.defaultModel(for: next)
        UserDefaults.standard.set(next.rawValue, forKey: Self.platformDefaultsKey)
        UserDefaults.standard.set(model, forKey: Self.modelDefaultsKey)
        await refreshKeyStatus()
    }

    func saveModel(_ nextModel: String) {
        let trimmed = nextModel.trimmingCharacters(in: .whitespacesAndNewlines)
        model = trimmed.isEmpty ? BYOKHarnessConfig.defaultModel(for: platform) : trimmed
        UserDefaults.standard.set(model, forKey: Self.modelDefaultsKey)
    }
}
