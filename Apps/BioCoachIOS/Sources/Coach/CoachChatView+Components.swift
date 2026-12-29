import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension CoachChatView {
    func proactiveBanner(_ signal: ProactiveCoachSignal) -> some View {
        Button {
            sendMessage(signal.prompt)
        } label: {
            BioSurfaceCard(tint: BioColor.consistency) {
                HStack(spacing: BioSpacing.sm) {
                    Image(systemName: signalIcon(for: signal.kind))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(BioColor.consistency)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(signal.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(signal.detail)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title3)
                        .foregroundStyle(BioColor.strength)
                }
            }
        }
        .buttonStyle(.plain)
    }

    func toolActionChip(_ action: CoachToolActionRecord, in message: CoachChatMessage) -> some View {
        HStack(spacing: 6) {
            Image(systemName: action.isMutation ? "checkmark.circle.fill" : "magnifyingglass")
                .font(.caption2)
                .foregroundStyle(action.isMutation ? BioColor.longevity : BioColor.readiness)
            VStack(alignment: .leading) {
                Text(action.title).font(.subheadline.weight(.medium))
                Text(action.isUndone ? "Undone" : action.detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if action.undoPayload != nil, !action.isUndone {
                Button("Undo") {
                    Task { await store.undo(action: action, in: message, executor: executor) }
                }
                .font(.caption2.bold())
                .foregroundStyle(BioColor.strength)
                .buttonStyle(.borderless)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }

    private func signalIcon(for kind: ProactiveSignalKind) -> String {
        switch kind {
        case .calendarConflict: "calendar.badge.exclamationmark"
        case .recoveryAdjustment: "moon.zzz.fill"
        case .progressPlateau: "chart.line.uptrend.xyaxis"
        case .weekPlanning: "calendar.badge.plus"
        }
    }

    var thinkingIndicator: some View {
        BioSurfaceCard {
            if store.liveActivitySteps.isEmpty {
                ProgressView("Thinking")
            }
            ForEach(store.liveActivitySteps) { step in
                HStack {
                    if step.isCompleted {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(BioColor.longevity)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    VStack(alignment: .leading) {
                        Text(step.title).font(.subheadline.weight(.medium))
                        if let detail = step.detail {
                            Text(detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}
