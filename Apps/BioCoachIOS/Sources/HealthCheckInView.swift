import SwiftUI

struct HealthCheckInView: View {
    @Bindable var store: HealthStore
    @Environment(\.bioSensorySafe) private var sensorySafe
    @State private var saveFeedbackTick = 0

    private var showsEditableForm: Bool {
        !store.isDeleted
            && (store.isEditingCheckIn || !store.hasSavedManualCheckIn)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.md) {
            HStack(spacing: BioSpacing.sm) {
                Image(systemName: "heart.text.square.fill")
                    .font(.subheadline.weight(.semibold))
                    .bioIconBadge(color: BioColor.longevity, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Daily Check-In")
                        .font(.headline)
                    Text("2-tap mood, energy & stress")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            contentSection
            actionButtons
        }
        .padding(BioSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bioCardChrome()
        .sensoryFeedback(.success, trigger: saveFeedbackTick) { _, _ in
            !sensorySafe
        }
    }

    @ViewBuilder
    private var contentSection: some View {
        if showsEditableForm {
            HealthCheckInFormView(draft: $store.draft)
        } else if let saved = store.todayManualRecord, !store.isDeleted {
            HealthCheckInSummaryView(record: saved)
        } else if store.isDeleted {
            Text("Check-in removed. Imported Health metrics remain intact.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if store.isDeleted {
            undoDeleteButton
        } else if store.isEditingCheckIn {
            editingButtons
        } else if store.hasSavedManualCheckIn {
            loggedButtons
        } else {
            saveButton
        }
    }

    private var undoDeleteButton: some View {
        Button("Undo Delete") {
            Task { await store.undoDelete() }
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier(AccessibilityID.healthUndoDeleteButton)
    }

    private var editingButtons: some View {
        HStack(spacing: 12) {
            saveButton
            Button("Cancel") {
                store.cancelEditing()
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AccessibilityID.healthCancelEditButton)
        }
    }

    private var loggedButtons: some View {
        HStack(spacing: 12) {
            if !store.isShowingRetryBanner {
                Button("Edit Check-In") {
                    store.startEditing()
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(AccessibilityID.healthEditButton)
            }
            Button("Delete Check-In") {
                Task { await store.deleteCheckIn() }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AccessibilityID.healthDeleteButton)
        }
    }

    private var saveButton: some View {
        Button {
            Task {
                await store.saveCheckIn()
                if !sensorySafe, store.hasSavedManualCheckIn {
                    saveFeedbackTick += 1
                }
            }
        } label: {
            Label("Save Check-In", systemImage: "checkmark.circle.fill")
        }
        .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.longevity))
        .accessibilityIdentifier(AccessibilityID.healthSaveButton)
    }
}
