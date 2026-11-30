import BioCoachCoach
import BioCoachDomain
import SwiftUI

struct TrainingExerciseEditorView: View {
    @ObservedObject var store: TrainingSessionStore
    let stimulus: TrainingCoverageGroup
    let availableEquipment: [String]
    let existing: TrainingExerciseDefinition?

    @Environment(\.dismiss) var dismiss
    @State var name: String
    @State var primaryMuscle: String
    @State var secondaryMuscles: String
    @State var equipment: String
    @State var cues: String
    @State var loadType: TrainingExerciseLoadType
    @State var loadEntry: TrainingExerciseLoadEntry
    @State var loadIncrementKg: Double
    @State var preferredSources: String
    @State var suggestionStatus: String?
    @State var isGenerating = false
    @State var exerciseID: String?
    @State var verifiedDemoURL: String?
    @State var verifiedDemoName: String?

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
}
