import BioCoachCoach
import BioCoachDomain
import Foundation

enum CoachConnectionState: Equatable {
    case idle
    case testing
    case connected(latencyMs: Int, summary: String, detail: String?)
    case failed(String)

    var isConnected: Bool {
        if case .connected = self {
            return true
        }
        return false
    }
}

extension CoachHarnessStore {
    func testConnection() async {
        let checkID = UUID()
        connectionCheckID = checkID
        let targetPlatform = platform
        let targetModel = model
        let targetEffort = reasoningEffort
        guard let apiKey = await readStoredKey(for: targetPlatform), !apiKey.isEmpty else {
            if connectionCheckID == checkID {
                connectionState = .idle
            }
            return
        }
        guard connectionCheckID == checkID else { return }
        connectionState = .testing
        let config = BYOKHarnessConfig(
            platform: targetPlatform,
            model: targetModel,
            apiKey: apiKey,
            reasoningEffort: targetEffort
        )
        let result = await BYOKProviderDiagnostics.testConnection(config: config, transport: transport)
        guard connectionCheckID == checkID else { return }
        if result.isConnected {
            discoveredModels = result.discoveredModels
            connectionState = .connected(
                latencyMs: result.latencyMs,
                summary: result.summary,
                detail: result.detail
            )
        } else {
            connectionState = .failed(result.detail ?? result.summary)
        }
    }

    func saveTrainingStyle(_ style: TrainingStylePreferences) async {
        do {
            try await styleRepo.save(style)
            trainingStyle = style
            onTrainingStyleChanged?(style)
            errorMessage = nil
        } catch {
            errorMessage = "Could not save training defaults."
        }
    }

    func addMemory(category: String, content: String) async {
        let cleanContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanContent.isEmpty else { return }
        let note = CoachMemoryNote(category: category, content: cleanContent, updatedAt: Date())
        do {
            try await memoryRepo.save(note)
            memories = try await memoryRepo.loadMemories()
            errorMessage = nil
        } catch {
            errorMessage = "Could not save context note."
        }
    }

    func updateMemory(_ note: CoachMemoryNote, category: String, content: String) async {
        let cleanContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanContent.isEmpty else { return }
        let updated = CoachMemoryNote(
            id: note.id,
            category: category,
            content: cleanContent,
            updatedAt: Date()
        )
        do {
            try await memoryRepo.save(updated)
            memories = try await memoryRepo.loadMemories()
            errorMessage = nil
        } catch {
            errorMessage = "Could not update context note."
        }
    }
}
