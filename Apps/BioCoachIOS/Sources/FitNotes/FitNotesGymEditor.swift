import BioCoachDomain
import SwiftUI

struct FitNotesGymEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var equipment: String
    @State private var plate: Double?
    @State private var saving = false
    let gym: TrainingVenueProfile
    let save: (TrainingVenueProfile) async -> Void

    init(gym: TrainingVenueProfile, save: @escaping (TrainingVenueProfile) async -> Void) {
        self.gym = gym
        self.save = save
        _name = State(initialValue: gym.name)
        _equipment = State(initialValue: gym.equipment.joined(separator: "\n"))
        _plate = State(initialValue: gym.smallestPlateKg)
    }

    var body: some View {
        NavigationStack {
            SpindleForm {
                TextField("Gym name", text: $name)
                TextField("Smallest plate (kg)", value: $plate, format: .number)
                    .keyboardType(.decimalPad)
                Section("Available equipment") {
                    TextField("One item per line", text: $equipment, axis: .vertical)
                        .lineLimit(4 ... 9)
                }
            }
            .navigationTitle(gym.name.isEmpty ? "Add Gym" : "Edit Gym")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await persist() } }
                        .disabled(saving || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || plate.map { !$0.isFinite || $0 <= 0 } == true)
                }
            }
        }
    }

    private func persist() async {
        saving = true
        defer { saving = false }
        var revised = gym
        revised.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        revised.equipment = equipment.split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
        revised.smallestPlateKg = plate
        await save(revised)
    }
}
