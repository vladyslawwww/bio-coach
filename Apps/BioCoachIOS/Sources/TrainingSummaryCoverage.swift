import BioCoachDomain
import SwiftUI

extension TrainingSummaryView {
    var coverageSection: some View {
        let plan = TrainingCoveragePlanner.plan(
            equipment: equipmentOverride ?? configuredVenueEquipment,
            availableMinutes: availableMinutes,
            history: store.state.history,
            feedback: store.state.feedback
        )
        return Section("Balanced coverage") {
            Text(
                "Choose today's equipment and time. "
                    + "Each movement gets a target from your log and recovery check."
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            Picker("Equipment", selection: equipmentBinding) {
                ForEach(TrainingEquipment.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingEquipmentPicker)
            Picker("Time", selection: $availableMinutes) {
                Text("15 min").tag(15)
                Text("30 min").tag(30)
                Text("45 min").tag(45)
            }
            .accessibilityIdentifier(AccessibilityID.trainingDurationPicker)
            ForEach(plan) { item in
                coverageExercise(item)
            }
        }
        .accessibilityIdentifier(AccessibilityID.trainingCoverageSection)
    }

    private func coverageExercise(_ item: TrainingCoveragePrescription) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("\(groupTitle(item.group)) · \(item.recommendation.exerciseName)")
                .font(.subheadline.weight(.semibold))
            Text(targetSummary(item.recommendation.target))
                .font(.footnote)
            Text(item.recommendation.explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
            Button(
                store.state.recommendation?.exerciseName == item.recommendation.exerciseName
                    ? "Selected for next session" : "Use this prescription"
            ) {
                store.selectRecommendation(item.recommendation)
            }
            .disabled(store.state.isSaving || store.state.isLoading)
            .accessibilityIdentifier(AccessibilityID.trainingUsePrescriptionButton)
        }
        .padding(.vertical, 4)
        .accessibilityIdentifier(AccessibilityID.trainingCoverageExercise)
    }

    private var configuredVenueEquipment: TrainingEquipment {
        guard
            store.state.venuePreferences.adaptsToVenueEquipment,
            let defaultVenueID = store.state.venuePreferences.defaultVenueID,
            let venue = store.state.venuePreferences.venues.first(where: { $0.id == defaultVenueID })
        else {
            return .gym
        }
        return venue.equipmentCategory ?? .gym
    }

    private var equipmentBinding: Binding<TrainingEquipment> {
        Binding(
            get: { equipmentOverride ?? configuredVenueEquipment },
            set: { equipmentOverride = $0 }
        )
    }

    private func groupTitle(_ group: TrainingCoverageGroup) -> String {
        switch group {
        case .lowerBody: "Legs"
        case .hipHinge: "Hips"
        case .push: "Push"
        case .pull: "Pull"
        case .trunk: "Core"
        }
    }

    func targetSummary(_ target: TrainingSetTarget) -> String {
        let load = target.loadKg.map { "\($0.formatted(.number.precision(.fractionLength(1)))) kg" }
            ?? "your baseline load"
        return "\(load) x \(target.reps) reps for \(target.sets) set(s)"
    }
}
