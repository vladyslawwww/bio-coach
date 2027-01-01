import SpindleAnalytics
import SwiftUI

/// Save while something changed, then what happened, with a way back.
struct GoalSaveBar: View {
    let goals: GoalStore
    let draft: GoalDraft

    var body: some View {
        if draft.isChanged || goals.status != nil {
            VStack(spacing: SpindleSpacing.sm) {
                if let status = goals.status, !draft.isChanged || goals.previous == nil {
                    HStack {
                        Text(status).font(.subheadline)
                        if goals.previous != nil {
                            Button("Undo") { act { await goals.undo() } }
                                .buttonStyle(SpindleTextButtonStyle())
                                .font(.body.weight(.semibold))
                                .accessibilityIdentifier(AccessibilityID.goalUndo)
                        }
                    }
                }
                if draft.isChanged {
                    Button("Save goals") { act { await goals.save(draft) } }
                        .buttonStyle(SpindlePrimaryButtonStyle())
                        .accessibilityIdentifier(AccessibilityID.goalSave)
                }
            }
            .foregroundStyle(SpindlePalette.ink)
            .frame(maxWidth: 620)
            .padding(.horizontal, SpindleSpacing.lg)
            .padding(.vertical, SpindleSpacing.sm)
            .frame(maxWidth: .infinity)
            .background(SpindlePalette.canvasPrimary)
        }
    }

    /// The status says how it went, and VoiceOver reads it either way.
    private func act(_ work: @escaping () async -> Void) {
        Task {
            await work()
            if let status = goals.status {
                AccessibilityNotification.Announcement(status).post()
            }
        }
    }
}
