import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension TodayView {
    func handlePrimaryAction(_ evaluated: EvaluatedRoutineItem) {
        switch evaluated.item.kind {
        case .weighIn, .bodyMeasurements:
            showBodySheet = true
        case .moodEnergyCheckIn:
            showMoodSheet = true
        case .morningSupplements, .eveningSupplements:
            triggerSupplementsAction()
        case .caffeineLog:
            showCaffeineSheet = true
        case .hydrationTarget:
            Task {
                _ = await wellness.logOneBottle()
                feedbackNotice = wellness.status
            }
        case .workoutOrMVS:
            onOpenTrain()
        case .eveningCloseout:
            handleMarkDone(evaluated)
        }
    }

    private func triggerSupplementsAction() {
        if wellness.snapshot.allSupplements.isEmpty {
            showSupplementsSheet = true
            return
        }
        Task {
            _ = await wellness.logAllDueSupplements()
            feedbackNotice = wellness.status
        }
    }

    func handleMarkDone(_ evaluated: EvaluatedRoutineItem) {
        let dayID = evaluation.dayID
        Task {
            if await dailyRoutine.markCompleted(itemID: evaluated.item.id, dayID: dayID) {
                feedbackNotice = "\(evaluated.item.title) done"
            }
        }
    }

    func handleSkip(_ evaluated: EvaluatedRoutineItem) {
        let dayID = evaluation.dayID
        Task {
            if await dailyRoutine.markSkipped(itemID: evaluated.item.id, dayID: dayID) {
                feedbackNotice = "Skipped \(evaluated.item.title) today — zero shame"
            }
        }
    }

    func handleResetItem(_ evaluated: EvaluatedRoutineItem) {
        let dayID = evaluation.dayID
        Task {
            if await dailyRoutine.clearOverride(itemID: evaluated.item.id, dayID: dayID) {
                feedbackNotice = "Restored \(evaluated.item.title)"
            }
        }
    }

    func handleUndo() {
        Task {
            if await dailyRoutine.undoLastChange() {
                feedbackNotice = dailyRoutine.status
            }
        }
    }
}

/// Focused 1-tap mood, energy, and stress sheet launched directly from the Today routine card.
struct TodayQuickMoodSheet: View {
    @Bindable var health: HealthStore
    let onSaved: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var mood = 3
    @State private var energy = 3
    @State private var stress = 3

    var body: some View {
        NavigationStack {
            Form {
                Section("Quick Check-In") {
                    Stepper("Mood: \(mood) / 5", value: $mood, in: 1 ... 5)
                    Stepper("Energy: \(energy) / 5", value: $energy, in: 1 ... 5)
                    Stepper("Stress: \(stress) / 5", value: $stress, in: 1 ... 5)
                }
            }
            .navigationTitle("Mood & Energy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: saveAndDismiss) }
            }
            .onAppear {
                if let saved = health.todaySnapshot?.mood {
                    mood = saved.moodScore
                    energy = saved.energyScore
                    stress = saved.stressScore
                }
            }
        }
    }

    private func saveAndDismiss() {
        health.draft.mood = mood
        health.draft.energy = energy
        health.draft.stress = stress
        Task {
            if await health.saveCheckIn() {
                onSaved("Mood & energy check-in saved")
                dismiss()
            }
        }
    }
}
