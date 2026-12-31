import BioCoachDomain
import SwiftUI

extension FitNotesExerciseSheet {
    var gymPreferences: TrainingVenuePreferences {
        trainingStore.state.venuePreferences
    }

    var selectedGym: TrainingVenueProfile? {
        gymPreferences.venues.first { $0.id == gymID }
    }

    var selectedMachine: GymMachineProfile? {
        selectedGym?.machines?.first { $0.id == machineID }
    }

    var matchingMachines: [GymMachineProfile] {
        let identity = exerciseID ?? TrainingExerciseIdentity.id(for: exerciseName)
        return (selectedGym?.machines ?? []).filter {
            $0.exerciseID == identity || $0.exerciseName.caseInsensitiveCompare(exerciseName) == .orderedSame
                || $0.id == machineID
        }
    }

    var currentTrainingDetails: TrainingSetDetails {
        let prior = editingEntry?.loggedSet.trainingDetails
        return TrainingSetDetails(
            category: category,
            machineName: selectedMachine?.name ?? prior?.machineName,
            gymName: selectedGym?.name ?? prior?.gymName,
            machineSettings: selectedMachine != nil || prior?.machineSettings != nil ? parsedSettings : nil,
            rpe: prior?.rpe,
            tempo: prior?.tempo,
            side: prior?.side,
            restSeconds: prior?.restSeconds,
            supersetGroup: prior?.supersetGroup,
            pain: prior?.pain
        )
    }

    struct MachineSettingDraft: Identifiable {
        let id = UUID()
        var name: String
        var value: String
    }

    private var parsedSettings: [String: String] {
        Dictionary(machineSettings.compactMap { row in
            let key = row.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, !row.value.isEmpty else { return nil }
            return (key, row.value)
        }, uniquingKeysWith: { _, latest in latest })
    }

    func seedEquipment(from set: ExerciseSetLog?) {
        let saved = gymPreferences.exerciseLibrary?.first { $0.id == exerciseID }
        if let set {
            gymID = set.venueID
            machineID = set.machineID
            category = set.trainingDetails?.category ?? (set.machineID == nil ? nil : .machine)
        } else {
            gymID = equipment?.gymID ?? gymPreferences.defaultVenueID
            machineID = equipment?.machineID
            category = equipment?.category
        }
        category = category ?? saved?.exerciseCategory
            ?? ExerciseCatalog.match(name: exerciseName).map { .init(equipment: $0.equipment) }
        setSettingsText(set?.trainingDetails?.machineSettings ?? selectedMachine?.settings)
    }

    func setSettingsText(_ settings: [String: String]?) {
        machineSettings = (settings ?? [:]).sorted { $0.key < $1.key }
            .map { .init(name: $0.key, value: $0.value) }
    }
}
