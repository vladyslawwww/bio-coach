import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension CoachChatView {
    func proactiveBanner(_ signal: ProactiveCoachSignal) -> some View {
        Button {
            sendMessage(signal.prompt)
        } label: {
            BioSurfaceCard {
                Text(signal.title).font(.body.weight(.semibold))
                Text(signal.detail).font(.subheadline).foregroundStyle(BioColor.inkMuted)
                Text("Ask Coach about this").font(.subheadline.weight(.semibold)).underline()
            }
            .foregroundStyle(BioColor.ink)
            .multilineTextAlignment(.leading)
        }
        .buttonStyle(.plain)
    }

    func toolActionChip(_ action: CoachToolActionRecord, in message: CoachChatMessage) -> some View {
        HStack(spacing: 6) {
            Image(systemName: action.isMutation ? "checkmark.circle.fill" : "magnifyingglass")
                .font(.footnote)
                .foregroundStyle(BioColor.inkMuted)
            VStack(alignment: .leading) {
                Text(action.title).font(.subheadline.weight(.medium))
                Text(action.isUndone ? "Undone" : action.detail).font(.footnote)
                    .foregroundStyle(BioColor.inkMuted)
            }
            Spacer()
            if action.undoPayload != nil, !action.isUndone {
                Button("Undo") {
                    Task { await store.undo(action: action, in: message, executor: executor) }
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .foregroundStyle(BioColor.ink)
                .buttonStyle(.borderless)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }

    var thinkingIndicator: some View {
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            if store.liveActivitySteps.isEmpty {
                ProgressView("Thinking")
            }
            ForEach(store.liveActivitySteps) { step in
                HStack {
                    if step.isCompleted {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(BioColor.ink)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    VStack(alignment: .leading) {
                        Text(step.title).font(.subheadline.weight(.medium))
                        if let detail = step.detail {
                            Text(detail).font(.footnote).foregroundStyle(BioColor.inkMuted)
                        }
                    }
                }
            }
        }
    }
}
