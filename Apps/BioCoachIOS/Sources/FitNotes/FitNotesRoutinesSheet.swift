import BioCoachDomain
import SwiftUI

/// Browse, launch, create, edit, or delete reusable FitNotes workout routines.
struct FitNotesRoutinesSheet: View {
    @ObservedObject var fitNotes: FitNotesWorkoutStore
    let onStartRoutine: (WorkoutRoutine) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var editingRoutine: WorkoutRoutine?
    @State private var showNewRoutine = false

    var body: some View {
        NavigationStack {
            List {
                if fitNotes.routines.isEmpty {
                    Section {
                        Text("No saved routines yet. Tap New to create one.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(fitNotes.routines) { routine in
                        routineRow(routine)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowBackground(Color.clear)
                    }
                }
            }
            .listStyle(.plain)
            .bioCanvasBackground()
            .navigationTitle("Routines")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { showNewRoutine = true } label: {
                        Label("New", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showNewRoutine) {
                FitNotesRoutineEditorSheet(existing: nil) { saved in
                    Task { await fitNotes.saveRoutine(saved) }
                }
            }
            .sheet(item: $editingRoutine) { routine in
                FitNotesRoutineEditorSheet(existing: routine) { saved in
                    Task { await fitNotes.saveRoutine(saved) }
                }
            }
        }
    }

    private func routineRow(_ routine: WorkoutRoutine) -> some View {
        BioSurfaceCard(tint: BioColor.readiness) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(routine.name)
                        .font(.headline)
                    Text("\(routine.exercises.count) exercises")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Menu {
                    Button("Edit", systemImage: "pencil") { editingRoutine = routine }
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { await fitNotes.deleteRoutine(id: routine.id) }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
            }
            Text(routine.exercises.map(\.exerciseName).joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Button {
                onStartRoutine(routine)
                dismiss()
            } label: {
                Label("Start Routine", systemImage: "play.fill")
            }
            .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.strength))
        }
    }
}
