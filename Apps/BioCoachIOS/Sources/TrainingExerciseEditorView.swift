import BioCoachCoach
import BioCoachDomain
import SwiftUI

struct TrainingExerciseEditorView: View {
    @ObservedObject var store: TrainingSessionStore
    let stimulus: TrainingCoverageGroup
    let availableEquipment: [String]
    let existing: TrainingExerciseDefinition?

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var primaryMuscle: String
    @State private var secondaryMuscles: String
    @State private var equipment: String
    @State private var cues: String
    @State private var loadType: TrainingExerciseLoadType
    @State private var loadEntry: TrainingExerciseLoadEntry
    @State private var loadIncrementKg: Double
    @State private var preferredSources: String
    @State private var suggestionStatus: String?
    @State private var isGenerating = false
    @State private var exerciseID: String?
    @State private var verifiedDemoURL: String?
    @State private var verifiedDemoName: String?

    init(
        store: TrainingSessionStore,
        stimulus: TrainingCoverageGroup,
        availableEquipment: [String],
        existing: TrainingExerciseDefinition? = nil
    ) {
        self.store = store
        self.stimulus = stimulus
        self.availableEquipment = availableEquipment
        self.existing = existing
        _name = State(initialValue: existing?.name ?? "")
        _primaryMuscle = State(initialValue: existing?.primaryMuscle ?? "")
        _secondaryMuscles = State(initialValue: existing?.secondaryMuscles.joined(separator: ", ") ?? "")
        _equipment = State(initialValue: existing?.equipment.joined(separator: ", ") ?? availableEquipment
            .joined(separator: ", "))
        _cues = State(initialValue: existing?.cues.joined(separator: "\n") ?? "")
        _loadType = State(initialValue: existing?.loadType ?? .externalLoad)
        _loadEntry = State(initialValue: existing?.loadEntry ?? .total)
        _loadIncrementKg = State(initialValue: existing?.loadIncrementKg ?? 1.25)
        _preferredSources = State(
            initialValue: store.state.venuePreferences.preferredDemoSources?.joined(separator: ", ") ?? ""
        )
        _exerciseID = State(initialValue: existing?.id)
        _verifiedDemoURL = State(initialValue: existing?.verifiedDemoURL)
        _verifiedDemoName = State(initialValue: existing?.verifiedDemoURL == nil ? nil : existing?.name)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Exercise") {
                    TextField("Name", text: $name)
                        .accessibilityIdentifier(AccessibilityID.trainingExerciseDefinitionName)
                    TextField("Primary muscle", text: $primaryMuscle)
                        .accessibilityIdentifier(AccessibilityID.trainingExercisePrimaryMuscle)
                    TextField("Secondary muscles, comma-separated", text: $secondaryMuscles)
                        .accessibilityIdentifier(AccessibilityID.trainingExerciseSecondaryMuscles)
                    TextField("Equipment, comma-separated", text: $equipment)
                        .accessibilityIdentifier(AccessibilityID.trainingExerciseEquipment)
                    TextField("One cue per line", text: $cues, axis: .vertical)
                        .lineLimit(2 ... 5)
                        .accessibilityIdentifier(AccessibilityID.trainingExerciseCues)
                }
                Section("Load tracking") {
                    Picker("Load type", selection: $loadType) {
                        Text("Bodyweight").tag(TrainingExerciseLoadType.bodyweight)
                        Text("External load").tag(TrainingExerciseLoadType.externalLoad)
                    }
                    Picker("Entry", selection: $loadEntry) {
                        Text("Per side").tag(TrainingExerciseLoadEntry.perSide)
                        Text("Total").tag(TrainingExerciseLoadEntry.total)
                    }
                    Stepper(value: $loadIncrementKg, in: 0.25 ... 50, step: 0.25) {
                        LabeledContent(
                            "Known increment",
                            value: "\(loadIncrementKg.formatted(.number.precision(.fractionLength(2)))) kg"
                        )
                    }
                    .disabled(loadType == .bodyweight)
                    Text("Movement focus: \(stimulus.rawValue)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section("Demonstration") {
                    TextField("Preferred YouTube channels, comma-separated", text: $preferredSources)
                        .accessibilityIdentifier(AccessibilityID.trainingExercisePreferredSources)
                    if verifiedDemoName == name, let rawURL = verifiedDemoURL, let url = URL(string: rawURL) {
                        Link("Open verified demonstration", destination: url)
                            .accessibilityIdentifier(AccessibilityID.trainingExerciseVerifiedDemo)
                    } else {
                        Text("A link appears only when a matching demonstration is independently verified.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Calibration set") {
                    Text(calibrationMessage)
                    Text("Review the cues before logging. You can skip and keep your workout as it is.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let suggestionStatus {
                    Section("Coach suggestion") {
                        Text(suggestionStatus)
                            .accessibilityIdentifier(AccessibilityID.trainingExerciseSuggestionStatus)
                    }
                }
                Section {
                    Button(isGenerating ? "Generating…" : "Suggest with approved coach") {
                        Task { await generateSuggestion() }
                    }
                    .disabled(isGenerating)
                    .accessibilityIdentifier(AccessibilityID.trainingExerciseGenerateButton)
                    Button(existing == nil ? "Save and use" : "Save changes and use") {
                        Task { await saveAndUse() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!isValid)
                    .accessibilityIdentifier(AccessibilityID.trainingExerciseSaveButton)
                    Button("Skip for now") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.trainingExerciseSkipButton)
                }
            }
            .navigationTitle(existing == nil ? "New exercise" : "Edit exercise")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private var definition: TrainingExerciseDefinition {
        TrainingExerciseDefinition(
            id: exerciseID ?? "manual-\(UUID().uuidString.lowercased())",
            name: name,
            primaryMuscle: primaryMuscle,
            secondaryMuscles: splitList(secondaryMuscles),
            equipment: splitList(equipment),
            cues: cues.split(whereSeparator: \.isNewline).map(String.init),
            stimulus: stimulus,
            loadType: loadType,
            loadEntry: loadEntry,
            loadIncrementKg: loadType == .bodyweight ? 0 : loadIncrementKg,
            verifiedDemoURL: verifiedDemoName == name ? verifiedDemoURL : nil
        )
    }

    private var isValid: Bool {
        definition.isSuitable(for: stimulus, availableEquipment: availableEquipment)
    }

    private var calibrationMessage: String {
        if loadType == .bodyweight {
            return "Start with a comfortable bodyweight set and adjust from your RIR."
        }
        let increment = loadIncrementKg.formatted(.number.precision(.fractionLength(2)))
        return "Start at \(increment) kg or the closest available increment, then adjust from your RIR."
    }

    private func splitList(_ value: String) -> [String] {
        value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    @MainActor
    private func generateSuggestion() async {
        isGenerating = true
        defer { isGenerating = false }
        await store.savePreferredDemoSources(splitList(preferredSources))
        let request = ExerciseGenerationRequest(stimulus: stimulus, availableEquipment: availableEquipment)
        guard let proposal = await store.generateExercise(for: request) else {
            suggestionStatus = store.state.refreshNotice
            return
        }
        exerciseID = proposal.id
        verifiedDemoURL = proposal.verifiedDemoURL
        verifiedDemoName = proposal.name
        name = proposal.name
        primaryMuscle = proposal.primaryMuscle
        secondaryMuscles = proposal.secondaryMuscles.joined(separator: ", ")
        equipment = proposal.equipment.joined(separator: ", ")
        cues = proposal.cues.joined(separator: "\n")
        loadType = proposal.loadType
        loadEntry = proposal.loadEntry
        loadIncrementKg = proposal.loadIncrementKg
        suggestionStatus = "Saved locally. Review the equipment, cues, and calibration set before using it."
    }

    @MainActor
    private func saveAndUse() async {
        await store.savePreferredDemoSources(splitList(preferredSources))
        await store.saveExercise(definition, selectsForWorkout: true)
        dismiss()
    }
}
