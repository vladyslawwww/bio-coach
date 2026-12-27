import BioCoachDomain
import SwiftUI

struct RecoveryReminderActionsPresentation {
    let actions: [RecoveryReminderAction]
    let onOpen: (RecoveryReminderAction) -> Void
    let onSkip: (String) -> Void
}

struct RecoveryReminderActionsSection: View {
    let presentation: RecoveryReminderActionsPresentation

    var body: some View {
        if !presentation.actions.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Today’s next steps").font(.headline)
                ForEach(presentation.actions, id: \.id) { action in
                    HStack {
                        Button(action.title) { presentation.onOpen(action) }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier(AccessibilityID.todayRecoveryOpen)
                        Button("Skip for today", role: .cancel) {
                            presentation.onSkip(action.id)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier(AccessibilityID.todayRecoverySkip)
                    }
                }
            }
            .padding()
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityIdentifier(AccessibilityID.todayRecoveryActions)
        }
    }
}
