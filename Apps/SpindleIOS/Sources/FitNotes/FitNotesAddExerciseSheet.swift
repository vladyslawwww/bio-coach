import SpindleDomain
import SwiftUI

struct FitNotesExerciseSelection: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let exerciseID: String?
    let loadKg: Double?
    let reps: Int?
    let restSeconds: Int?
    var gymID: String?
    var machineID: String?
    var category: TrainingExerciseCategory?
}

/// Fast FitNotes-style exercise picker: muscle pills, search, recent/custom exercises, and 1-tap create.
struct FitNotesAddExerciseSheet: View {
    let history: [WorkoutSession]
    let gymPreferences: GymSettings
    let onSelect: (FitNotesExerciseSelection) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) var colorScheme
    @State private var query = ""
    @State private var category: TrainingExerciseCategory?
    @State var selectedMuscle: MuscleGroup?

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
        ExerciseCatalog.search(query: query, muscle: selectedMuscle).filter {
            category == nil || TrainingExerciseCategory(equipment: $0.equipment) == category
        }
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func hasExactMatch(in items: [ExerciseDefinition]) -> Bool {
        let lower = trimmedQuery.lowercased()
        return items.contains { $0.name.lowercased() == lower }
            || customHistoryNames.contains { $0.lowercased() == lower }
            || gymPreferences.exerciseLibrary.contains { $0.name.lowercased() == lower }
    }

    var body: some View {
        let items = catalogItems
        NavigationStack {
            VStack(spacing: 0) {
                muscleFilterStrip
                SpindleList {
                    Picker("Equipment", selection: $category) {
                        Text("All").tag(nil as TrainingExerciseCategory?)
                        ForEach(TrainingExerciseCategory.allCases, id: \.self) { kind in
                            Text(kind.title).tag(Optional(kind))
                        }
                    }
                    savedEquipmentSections
                    // A known name, such as RDL, is offered before making a new exercise of it.
                    let isKnown = ExerciseCatalog.knowsName(trimmedQuery)
                    if !isKnown {
                        createSection(listing: items)
                    }

                    if !customHistoryNames.isEmpty, selectedMuscle == nil, category == nil {
                        Section("Your custom exercises") {
                            ForEach(customHistoryNames, id: \.self) { name in
                                Button {
                                    onSelect(FitNotesExerciseSelection(
                                        name: name,
                                        exerciseID: nil,
                                        loadKg: nil,
                                        reps: nil,
                                        restSeconds: nil
                                    ))
                                    dismiss()
                                } label: {
                                    Text(name).font(.headline).foregroundStyle(SpindlePalette.ink)
                                }
                            }
                        }
                    }

                    Section("Exercises (\(items.count))") {
                        ForEach(items) { item in
                            Button {
                                onSelect(FitNotesExerciseSelection(
                                    name: item.name,
                                    exerciseID: item.id,
                                    loadKg: nil,
                                    reps: nil,
                                    restSeconds: nil
                                ))
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.headline).foregroundStyle(SpindlePalette.ink)
                                    Text("\(item.primaryMuscle.displayName) · \(item.equipment.displayName)")
                                        .font(.footnote)
                                        .foregroundStyle(SpindlePalette.inkMuted)
                                }
                            }
                        }
                    }
                    if isKnown {
                        createSection(listing: items)
                    }
                }
                .listStyle(.insetGrouped)
            }
            .searchable(text: $query, prompt: "Search or type new exercise")
            .navigationTitle("Add exercise")
            .navigationBarTitleDisplayMode(.inline)
            .spindleKeyboardDismiss()
            .spindleCanvasBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func createSection(listing items: [ExerciseDefinition]) -> some View {
        if !trimmedQuery.isEmpty, !hasExactMatch(in: items) {
            Section {
                Button {
                    onSelect(FitNotesExerciseSelection(
                        name: trimmedQuery,
                        exerciseID: nil,
                        loadKg: nil,
                        reps: nil,
                        restSeconds: nil,
                        category: category
                    ))
                    dismiss()
                } label: {
                    Label("Create \"\(trimmedQuery)\"", systemImage: "plus.circle.fill")
                        .font(.headline)
                        .foregroundStyle(SpindlePalette.ink)
                }
            }
        }
    }

    @ViewBuilder
    private var savedEquipmentSections: some View {
        if
            let gym = gymPreferences.venues.first(where: { $0.id == gymPreferences.defaultVenueID }),
            category == nil || category == .machine
        {
            let machines = gym.machines.filter { matches($0.name) || matches($0.exerciseName) }
            if !machines.isEmpty {
                Section(gym.name) {
                    ForEach(machines) { machine in
                        Button {
                            onSelect(FitNotesExerciseSelection(
                                name: machine.exerciseName,
                                exerciseID: machine.exerciseID,
                                loadKg: nil,
                                reps: nil,
                                restSeconds: nil,
                                gymID: gym.id,
                                machineID: machine.id,
                                category: .machine
                            ))
                            dismiss()
                        } label: {
                            VStack(alignment: .leading) {
                                Text(machine.exerciseName)
                                Text(machine.name).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                            }
                        }
                    }
                }
            }
        }
        let custom = gymPreferences.exerciseLibrary.filter {
            matches($0.name) && (category == nil || category == $0.exerciseCategory)
        }
        if !custom.isEmpty {
            Section("Saved exercises") {
                ForEach(custom) { exercise in
                    Button(exercise.name) {
                        onSelect(FitNotesExerciseSelection(
                            name: exercise.name,
                            exerciseID: exercise.id,
                            loadKg: nil,
                            reps: nil,
                            restSeconds: nil,
                            category: exercise.exerciseCategory
                        ))
                        dismiss()
                    }
                }
            }
        }
    }

    private func matches(_ name: String) -> Bool {
        trimmedQuery.isEmpty || name.localizedCaseInsensitiveContains(trimmedQuery)
    }
}
