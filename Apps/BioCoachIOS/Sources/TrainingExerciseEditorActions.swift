import BioCoachCoach
import BioCoachDomain
import SwiftUI

extension TrainingExerciseEditorView {
    var definition: TrainingExerciseDefinition {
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

    var isValid: Bool {
        definition.isSuitable(for: stimulus, availableEquipment: availableEquipment)
    }

    var calibrationMessage: String {
        if loadType == .bodyweight {
            return "Start with a comfortable bodyweight set and adjust from your RIR."
        }
        let increment = loadIncrementKg.formatted(.number.precision(.fractionLength(2)))
        return "Start at \(increment) kg or the closest available increment, then adjust from your RIR."
    }

    func splitList(_ value: String) -> [String] {
        value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    @MainActor
    func generateSuggestion() async {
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
    func saveAndUse() async {
        await store.savePreferredDemoSources(splitList(preferredSources))
        guard await store.saveExercise(definition, selectsForWorkout: true) else {
            suggestionStatus = store.state.refreshNotice
            return
        }
        dismiss()
    }
}
