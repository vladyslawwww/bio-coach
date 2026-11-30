import BioCoachDomain
import SwiftUI

extension WellnessRoutineView {
    @ViewBuilder
    var proposalSection: some View {
        if let proposal = store.snapshot.pendingProposal {
            Section("Supplement proposal") {
                Text(proposal.reason)
                LabeledContent("Evidence", value: proposal.evidence)
                LabeledContent("Uncertainty", value: proposal.uncertainty)
                Text("Your current schedule stays active until you approve this change.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Approve proposed schedule") { Task { await store.approveProposal() } }
                    .accessibilityIdentifier(AccessibilityID.wellnessApproveProposal)
                Button("Keep current schedule") { Task { await store.rejectProposal() } }
                    .accessibilityIdentifier(AccessibilityID.wellnessRejectProposal)
            }
        }
    }

    @ViewBuilder
    var pauseProposalSection: some View {
        if let pauseProposal = store.snapshot.pendingPauseProposal {
            Section("Possible calendar disruption") {
                Text(pauseProposal.reason)
                LabeledContent(
                    "From",
                    value: pauseProposal.startDate.formatted(date: .abbreviated, time: .omitted)
                )
                LabeledContent(
                    "Through",
                    value: pauseProposal.endDate.formatted(date: .abbreviated, time: .omitted)
                )
                Text("Nothing changes until you confirm. Your existing logs stay saved.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Pause routine for these dates") { Task { await store.confirmPause() } }
                    .accessibilityIdentifier(AccessibilityID.wellnessConfirmPause)
                Button("Keep routine as it is") { Task { await store.dismissPauseProposal() } }
                    .accessibilityIdentifier(AccessibilityID.wellnessDismissPause)
            }
        }
    }

    @ViewBuilder
    var pauseSection: some View {
        if let pause = store.snapshot.routinePause, pause.isActive(at: Date()) {
            Section("Routine pause") {
                Text("Prompts are paused. Water and supplement logs remain available.")
                LabeledContent(
                    "Resume date",
                    value: pause.endDate.formatted(date: .abbreviated, time: .omitted)
                )
                Button("Resume routine now") { Task { await store.endPause(at: Date()) } }
                    .accessibilityIdentifier(AccessibilityID.wellnessEndPause)
            }
        }
    }
}
