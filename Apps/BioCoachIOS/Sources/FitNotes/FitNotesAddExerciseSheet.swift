import BioCoachDomain
import SwiftUI

struct FitNotesExerciseSelection: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let exerciseID: String?
    let loadKg: Double?
    let reps: Int?
    let restSeconds: Int
}

/// Fast FitNotes-style exercise picker: muscle pills, search, recent/custom exercises, and 1-tap create.
struct FitNotesAddExerciseSheet: View {
    let history: [WorkoutSession]
    let onSelect: (FitNotesExerciseSelection) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var query = ""
    @State private var selectedMuscle: MuscleGroup?

    private var customHistoryNames: [String] {
        var seen: Set<String> = []
        var names: [String] = []
        for set in history.reversed().flatMap(\.sets) {
            let trimmed = set.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.lowercased()
            guard !trimmed.isEmpty, !seen.contains(key), ExerciseCatalog.match(name: trimmed) == nil else {
                continue
            }
            seen.insert(key)
            names.append(trimmed)
        }
        return names.filter { name in
            let queryText = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return queryText.isEmpty || name.lowercased().contains(queryText)
        }
    }

    private var catalogItems: [ExerciseDefinition] {
        ExerciseCatalog.search(query: query, muscle: selectedMuscle)
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasExactMatch: Bool {
        let lower = trimmedQuery.lowercased()
        return catalogItems.contains { $0.name.lowercased() == lower }
            || customHistoryNames.contains { $0.lowercased() == lower }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                muscleFilterStrip
                List {
                    if !trimmedQuery.isEmpty, !hasExactMatch {
                        Section {
                            Button {
                                onSelect(FitNotesExerciseSelection(
                                    name: trimmedQuery,
                                    exerciseID: nil,
                                    loadKg: nil,
                                    reps: nil,
                                    restSeconds: 90
                                ))
                                dismiss()
                            } label: {
                                Label("Create \"\(trimmedQuery)\"", systemImage: "plus.circle.fill")
                                    .font(.headline)
                                    .foregroundStyle(BioColor.strength)
                            }
                        }
                    }

                    if !customHistoryNames.isEmpty, selectedMuscle == nil {
                        Section("Your custom exercises") {
                            ForEach(customHistoryNames, id: \.self) { name in
                                Button {
                                    onSelect(FitNotesExerciseSelection(
                                        name: name,
                                        exerciseID: nil,
                                        loadKg: nil,
                                        reps: nil,
                                        restSeconds: 90
                                    ))
                                    dismiss()
                                } label: {
                                    Text(name).font(.headline).foregroundStyle(.primary)
                                }
                            }
                        }
                    }

                    Section("Exercises (\(catalogItems.count))") {
                        ForEach(catalogItems) { item in
                            Button {
                                onSelect(FitNotesExerciseSelection(
                                    name: item.name,
                                    exerciseID: item.id,
                                    loadKg: nil,
                                    reps: item.minReps,
                                    restSeconds: 90
                                ))
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.headline).foregroundStyle(.primary)
                                    Text("\(item.primaryMuscle.displayName) · \(item.equipment.displayName)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .searchable(text: $query, prompt: "Search or type new exercise")
            .navigationTitle("Add Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private var muscleFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                musclePill(title: "All", muscle: nil)
                ForEach(MuscleGroup.allCases) { muscle in
                    musclePill(title: muscle.displayName, muscle: muscle)
                }
            }
            .padding(.horizontal, BioSpacing.md)
            .padding(.vertical, BioSpacing.xs)
        }
    }

    private func musclePill(title: String, muscle: MuscleGroup?) -> some View {
        let active = selectedMuscle == muscle
        let activeText: Color = colorScheme == .dark ? BioColor.canvasPrimary : .white
        return Button {
            selectedMuscle = muscle
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(active ? BioColor.strength : BioColor.surfaceCard, in: Capsule())
                .foregroundStyle(active ? activeText : Color.primary)
        }
        .buttonStyle(.plain)
    }
}
