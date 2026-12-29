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

struct CoachLiveActivityStep: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let detail: String?
    var isCompleted: Bool
}

extension CoachHarnessStore {
    func testConnection() async {
        let targetPlatform = platform
        let targetModel = model
        guard let apiKey = await readStoredKey(for: targetPlatform), !apiKey.isEmpty else {
            connectionState = .idle
            return
        }
        connectionState = .testing
        let config = BYOKHarnessConfig(
            platform: targetPlatform,
            model: targetModel,
            apiKey: apiKey,
            reasoningEffort: reasoningEffort
        )
        let result = await BYOKProviderDiagnostics.testConnection(config: config, transport: transport)
        guard platform == targetPlatform else { return }
        discoveredModels = result.discoveredModels
        if result.isConnected {
            if let recommended = result.recommendedModel, targetModel == model {
                saveModel(recommended)
            }
            let detail = result.recommendedModel.map { "Auto-selected \($0)." } ?? result.detail
            connectionState = .connected(
                latencyMs: result.latencyMs,
                summary: result.summary,
                detail: detail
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
            try await memoryRepo.upsert(note)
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
            try await memoryRepo.upsert(updated)
            memories = try await memoryRepo.loadMemories()
            errorMessage = nil
        } catch {
            errorMessage = "Could not update context note."
        }
    }

    func recordLiveEvent(_ event: BYOKTurnEvent) {
        switch event {
        case .thinking:
            if liveActivitySteps.isEmpty {
                liveActivitySteps.append(
                    CoachLiveActivityStep(title: "Thinking", detail: nil, isCompleted: false)
                )
            }
        case let .callingTool(name):
            markPendingStepsComplete()
            let readable = name.replacingOccurrences(of: "_", with: " ").capitalized
            liveActivitySteps.append(
                CoachLiveActivityStep(title: readable, detail: "Running...", isCompleted: false)
            )
        case let .toolCompleted(record):
            if let last = liveActivitySteps.indices.last {
                liveActivitySteps[last] = CoachLiveActivityStep(
                    title: record.title,
                    detail: record.detail,
                    isCompleted: true
                )
            }
        case .replying:
            markPendingStepsComplete()
            liveActivitySteps.append(
                CoachLiveActivityStep(title: "Writing reply", detail: nil, isCompleted: false)
            )
        }
    }

    private func markPendingStepsComplete() {
        for idx in liveActivitySteps.indices {
            liveActivitySteps[idx].isCompleted = true
        }
    }
}
