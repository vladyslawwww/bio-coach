import BioCoachDomain
import SwiftUI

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
