import SwiftUI

struct HealthCheckInView: View {
    @Bindable var store: HealthStore

    private var showsEditableForm: Bool {
        store.authStatus != .notDetermined
            && !store.isDeleted
            && !store.isShowingRetryBanner
            && (store.isEditingCheckIn || !store.hasSavedManualCheckIn)
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("Daily Check-In")
                .font(.headline)
            contentSection
            actionButtons
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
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
        if store.authStatus == .notDetermined {
            EmptyView()
        } else if store.isDeleted {
            undoDeleteButton
        } else if store.isEditingCheckIn {
            editingButtons
        } else if store.hasSavedManualCheckIn {
            loggedButtons
        } else if !store.isShowingRetryBanner {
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
        Button("Save Check-In") {
            Task { await store.saveCheckIn() }
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier(AccessibilityID.healthSaveButton)
    }
}
