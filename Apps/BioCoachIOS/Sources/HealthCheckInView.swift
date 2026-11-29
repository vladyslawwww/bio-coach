import SwiftUI

struct HealthCheckInView: View {
    @Bindable var store: HealthStore

    var body: some View {
        VStack(spacing: 12) {
            Text("Daily Check-In")
                .font(.headline)
            steppersSection
            Toggle("Log nutrition manually", isOn: $store.savesNutrition)
            if store.savesNutrition {
                TextField("Calories (kcal)", value: $store.manualCalories, format: .number)
                    .keyboardType(.numberPad)
                TextField("Protein (g)", value: $store.manualProtein, format: .number)
                    .keyboardType(.decimalPad)
                TextField("Carbs (g)", value: $store.manualCarbs, format: .number)
                    .keyboardType(.decimalPad)
                TextField("Fat (g)", value: $store.manualFat, format: .number)
                    .keyboardType(.decimalPad)
            }
            actionButtons
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private var steppersSection: some View {
        VStack(spacing: 8) {
            Stepper("Mood: \(store.manualMood)/5", value: $store.manualMood, in: 1 ... 5)
            Stepper("Energy: \(store.manualEnergy)/5", value: $store.manualEnergy, in: 1 ... 5)
            Stepper("Stress: \(store.manualStress)/5", value: $store.manualStress, in: 1 ... 5)
        }
        .font(.subheadline)
    }

    @ViewBuilder
    private var actionButtons: some View {
        if store.isDeleted {
            Button("Undo Delete") {
                Task { await store.undoDelete() }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AccessibilityID.healthUndoDeleteButton)
        } else if store.isEditingCheckIn {
            editingButtons
        } else if store.todaySnapshot?.mood != nil {
            loggedButtons
        } else if store.bannerMessage?.contains("Retry") != true {
            saveButton
        }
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
            if store.bannerMessage?.contains("Retry") != true {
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
