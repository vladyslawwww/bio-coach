import SpindleAnalytics
import SpindleDomain
import SwiftUI

extension CoachChatView {
    func proactiveBanner(_ signal: ProactiveCoachSignal) -> some View {
        Button {
            sendMessage(signal.prompt)
        } label: {
            SpindleSurfaceCard {
                Text(signal.title).font(.body.weight(.semibold))
                Text(signal.detail).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
                Text("Ask Coach about this").font(.subheadline.weight(.semibold)).underline()
            }
            .foregroundStyle(SpindlePalette.ink)
            .multilineTextAlignment(.leading)
        }
        .buttonStyle(.plain)
    }

    func toolActionChip(_ action: CoachToolActionRecord, in message: CoachChatMessage) -> some View {
        HStack(spacing: 6) {
            Image(systemName: action.isMutation ? "checkmark.circle.fill" : "magnifyingglass")
                .font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
            VStack(alignment: .leading) {
                Text(action.title).font(.subheadline.weight(.medium))
                Text(action.isUndone ? "Undone" : action.detail).font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            Spacer()
            if action.undoPayload != nil, !action.isUndone {
                Button("Undo") {
                    Task { await store.undo(action: action, in: message, executor: executor) }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpindlePalette.ink)
                .buttonStyle(SpindleTextButtonStyle())
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }

    var thinkingIndicator: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            if store.liveActivitySteps.isEmpty {
                ProgressView("Thinking")
            }
            ForEach(store.liveActivitySteps) { step in
                HStack {
                    if step.isCompleted {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(SpindlePalette.ink)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    VStack(alignment: .leading) {
                        Text(step.title).font(.subheadline.weight(.medium))
                        if let detail = step.detail {
                            Text(detail).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                        }
                    }
                }
            }
        }
    }
}
