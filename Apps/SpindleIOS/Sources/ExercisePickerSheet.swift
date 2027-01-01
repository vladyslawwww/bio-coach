import SpindleDomain
import SwiftUI

/// Searchable SFR-ranked exercise catalog and joint-safe substitution picker.
struct ExercisePickerSheet: View {
    let currentExerciseName: String
    let jointPainFlagged: Bool
    let onSelect: (ExerciseDefinition) -> Void
    let onCancel: () -> Void

    @State private var query = ""
    @State private var selectedMuscle: MuscleGroup?
    @State private var lowJointStressOnly: Bool

    init(
        currentExerciseName: String,
        jointPainFlagged: Bool = false,
        onSelect: @escaping (ExerciseDefinition) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.currentExerciseName = currentExerciseName
        self.jointPainFlagged = jointPainFlagged
        self.onSelect = onSelect
        self.onCancel = onCancel
        _lowJointStressOnly = State(initialValue: jointPainFlagged)
    }

    private var swaps: [ExerciseDefinition] {
        ExerciseCatalog.substitutions(
            for: currentExerciseName,
            maxJointStress: lowJointStressOnly ? .low : nil
        )
    }

    private var filteredCatalog: [ExerciseDefinition] {
        ExerciseCatalog.search(query: query, muscle: selectedMuscle).filter { item in
            !lowJointStressOnly || item.jointStress == .low
        }
    }

    var body: some View {
        NavigationStack {
            SpindleList {
                filterSection
                if !swaps.isEmpty, query.isEmpty, selectedMuscle == nil {
                    Section("Easier to recover from") {
                        ForEach(swaps.prefix(5)) { item in
                            exerciseRow(item, isPrimaryButton: item.id == swaps.first?.id)
                        }
                    }
                }
                Section("Exercise library (\(filteredCatalog.count))") {
                    ForEach(filteredCatalog) { item in
                        exerciseRow(
                            item,
                            isPrimaryButton: swaps.isEmpty && item.id == filteredCatalog.first?.id
                        )
                    }
                }
            }
            .searchable(text: $query, prompt: "Search lifts, muscles, equipment")
            .navigationTitle("Exercise catalog")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
            }
        }
    }

    private var filterSection: some View {
        Section {
            Picker("Muscle group", selection: $selectedMuscle) {
                Text("All muscles").tag(MuscleGroup?.none)
                ForEach(MuscleGroup.allCases) { muscle in
                    Text(muscle.displayName).tag(Optional(muscle))
                }
            }
            Toggle("Low joint stress only", isOn: $lowJointStressOnly)
        }
    }

    @ViewBuilder
    private func exerciseRow(_ item: ExerciseDefinition, isPrimaryButton: Bool) -> some View {
        let button = Button {
            onSelect(item)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(item.name)
                        .font(.headline)
                        .foregroundStyle(SpindlePalette.ink)
                    Spacer()
                    Text("Recovery \(item.stimulusToFatigueRatio) of 5")
                        .font(.footnote.bold())
                        .foregroundStyle(.tint)
                }
                Text(exerciseSubtitle(item))
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
                Text(item.cue)
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
        }
        .buttonStyle(.plain)
        button
    }

    private func exerciseSubtitle(_ item: ExerciseDefinition) -> String {
        let range = "\(item.minReps)-\(item.maxReps) reps"
        return "\(item.primaryMuscle.displayName) · \(item.equipment.displayName) · \(range)"
    }
}
