import BioCoachDomain
import SwiftUI

extension FitNotesExerciseSheet {
    var trainingEquipmentControls: some View {
        DisclosureGroup(isExpanded: $showEquipmentDetails) {
            Picker("Equipment", selection: $category) {
                Text("Unspecified").tag(nil as TrainingExerciseCategory?)
                ForEach(TrainingExerciseCategory.allCases, id: \.self) { kind in
                    Text(kind.title).tag(Optional(kind))
                }
            }
            if !gymPreferences.venues.isEmpty {
                Picker("Gym", selection: $gymID) {
                    Text("Default gym").tag(nil as String?)
                    ForEach(gymPreferences.venues) { gym in Text(gym.name).tag(Optional(gym.id)) }
                }
                .disabled(editingEntry != nil)
                .onChange(of: gymID) { old, new in
                    if old != new, selectedMachine == nil {
                        machineID = nil
                    }
                }
            }
            if category == .machine || machineID != nil {
                if !matchingMachines.isEmpty {
                    Picker("Machine", selection: $machineID) {
                        Text("Unspecified").tag(nil as String?)
                        ForEach(matchingMachines) { machine in Text(machine.name).tag(Optional(machine.id)) }
                    }
                    .disabled(editingEntry != nil)
                    .onChange(of: machineID) { _, _ in
                        if editingEntry == nil {
                            setSettingsText(selectedMachine?.settings)
                        }
                    }
                }
                if selectedMachine != nil || editingEntry?.loggedSet.trainingDetails?.machineName != nil {
                    ForEach($machineSettings) { $row in
                        HStack {
                            TextField("Setting", text: $row.name)
                            TextField("Position", text: $row.value, axis: .vertical)
                            Button("Remove setting", systemImage: "minus.circle") {
                                machineSettings.removeAll { $0.id == row.id }
                            }
                            .labelStyle(.iconOnly)
                        }
                    }
                    Button("Add machine setting", systemImage: "plus") {
                        machineSettings.append(.init(name: "", value: ""))
                    }
                }
            }
        } label: {
            Label(selectedMachine?.name ?? category?.title ?? "Equipment", systemImage: "slider.horizontal.3")
        }
        .font(.subheadline)
    }
}
