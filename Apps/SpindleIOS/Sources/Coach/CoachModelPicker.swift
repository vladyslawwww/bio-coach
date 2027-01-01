import SpindleCoach
import SwiftUI

struct CoachModelPicker: View {
    @ObservedObject var store: CoachHarnessStore

    var body: some View {
        Picker("Model", selection: Binding(
            get: { store.model },
            set: { store.saveModel($0) }
        )) {
            if !store.discoveredModels.contains(where: { $0.id == store.model }) {
                Text(store.model).tag(store.model)
            }
            ForEach(store.discoveredModels) { model in
                Text(model.displayName + (model.isFreeTierFriendly ? " · Free" : "")).tag(model.id)
            }
        }
    }
}

struct CoachEffortPicker: View {
    @ObservedObject var store: CoachHarnessStore

    var body: some View {
        Picker("Reasoning effort", selection: Binding(
            get: { store.reasoningEffort },
            set: { store.saveReasoningEffort($0) }
        )) {
            ForEach(BYOKReasoningEffort.allCases, id: \.self) { effort in
                Text(effort.displayName).tag(effort)
            }
        }
    }
}

extension CoachConnectionState {
    var tint: Color {
        switch self {
        case .idle, .testing: SpindlePalette.inkMuted
        case .connected: SpindlePalette.ink
        case .failed: .red
        }
    }

    var status: String {
        switch self {
        case .idle: "Not connected"
        case .testing: "Testing connection"
        case let .connected(latency, _, _): "Connected · \(latency) ms"
        case .failed: "Connection failed"
        }
    }
}
