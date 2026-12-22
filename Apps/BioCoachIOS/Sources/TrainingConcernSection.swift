import BioCoachDomain
import SwiftUI

struct TrainingConcernSection: View {
    @ObservedObject var store: TrainingSessionStore
    @State private var showsConcernTypeDialog = false
    @State private var decisionToConfirm: TrainingConcernDecision?

    var body: some View {
        Group {
            if let concern = store.state.pendingConcern {
                decisionSection(concern)
            } else if store.state.concernDecision == .pause {
                pausedSection
            } else if store.state.concernDecision == .skip {
                skippedSection
            } else {
                reportSection
            }
        }
        .confirmationDialog(
            "Report a training concern",
            isPresented: $showsConcernTypeDialog,
            titleVisibility: .visible
        ) {
            Button("Pain") { Task { await store.reportConcern(.pain) } }
                .accessibilityIdentifier(AccessibilityID.trainingConcernPainOption)
            Button("Illness") { Task { await store.reportConcern(.illness) } }
                .accessibilityIdentifier(AccessibilityID.trainingConcernIllnessOption)
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            decisionConfirmationTitle,
            isPresented: decisionDialogIsPresented,
            titleVisibility: .visible
        ) {
            if let decisionToConfirm {
                Button(decisionConfirmationAction, role: decisionToConfirm == .skip ? .destructive : nil) {
                    Task { await store.resolveConcern(decisionToConfirm) }
                    self.decisionToConfirm = nil
                }
                .accessibilityIdentifier(AccessibilityID.trainingConcernConfirmChoice)
            }
            Button("Keep saved plan", role: .cancel) { decisionToConfirm = nil }
                .accessibilityIdentifier(AccessibilityID.trainingConcernCancelChoice)
        } message: {
            Text("The saved plan will stay unchanged until you confirm this choice.")
        }
    }

    private var reportSection: some View {
        Section("Training check-in") {
            Text("If pain or illness may affect today's training, tell Bio-Coach before changing the plan.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Report pain or illness") { showsConcernTypeDialog = true }
                .accessibilityIdentifier(AccessibilityID.trainingConcernReportButton)
        }
    }

    private func decisionSection(_ concern: TrainingConcern) -> some View {
        Section("Plan decision needed") {
            Text(concern == .pain
                ? "You reported pain. Your saved plan is still here, "
                + "and progression is on hold while you decide."
                :
                "You reported illness. Your saved plan is still here, "
                + "and progression is on hold while you decide.")
                .font(.callout)
                .accessibilityIdentifier(AccessibilityID.trainingConcernStatus)
            Text("Bio-Coach cannot assess symptoms or advise treatment.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Pause today's training") { decisionToConfirm = .pause }
                .accessibilityIdentifier(AccessibilityID.trainingConcernPauseButton)
            Button("Skip this session") { decisionToConfirm = .skip }
                .accessibilityIdentifier(AccessibilityID.trainingConcernSkipButton)
            Button("Consider an alternative") { decisionToConfirm = .alternative }
                .accessibilityIdentifier(AccessibilityID.trainingConcernAlternativeButton)
        }
    }

    private var pausedSection: some View {
        Section("Training paused") {
            Text("Your saved plan is unchanged. Resume it when you decide you are ready.")
                .font(.callout)
                .accessibilityIdentifier(AccessibilityID.trainingConcernStatus)
            Button("Resume saved plan") { Task { await store.resumePausedPlan() } }
                .accessibilityIdentifier(AccessibilityID.trainingConcernResumeButton)
        }
    }

    private var skippedSection: some View {
        Section("Session skipped") {
            Text("This session was skipped. Your training history is unchanged.")
                .font(.callout)
                .accessibilityIdentifier(AccessibilityID.trainingConcernStatus)
        }
    }

    private var decisionDialogIsPresented: Binding<Bool> {
        Binding(
            get: { decisionToConfirm != nil },
            set: {
                if !$0 {
                    decisionToConfirm = nil
                }
            }
        )
    }

    private var decisionConfirmationTitle: String {
        switch decisionToConfirm {
        case .pause: "Pause the saved training plan?"
        case .skip: "Skip this planned session?"
        case .alternative: "Review an alternative?"
        case nil: "Confirm training choice"
        }
    }

    private var decisionConfirmationAction: String {
        switch decisionToConfirm {
        case .pause: "Confirm pause"
        case .skip: "Confirm skip"
        case .alternative: "Show alternatives"
        case nil: "Confirm"
        }
    }
}
