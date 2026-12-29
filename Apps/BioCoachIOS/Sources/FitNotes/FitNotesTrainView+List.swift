import SwiftUI

extension FitNotesTrainView {
    var exerciseListBody: some View {
        List {
            weeklyCard
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            if hasTopBanner {
                Section { statusBanners }
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            Section {
                ForEach(groups) { group in
                    exerciseRow(group)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        .listRowBackground(BioColor.surfaceCard)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                Task {
                                    await fitNotes.removeExerciseGroup(
                                        group,
                                        in: trainingStore,
                                        onWorkoutSaved: onWorkoutSaved
                                    )
                                }
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                Task {
                                    await fitNotes.removeExerciseGroup(
                                        group,
                                        in: trainingStore,
                                        onWorkoutSaved: onWorkoutSaved
                                    )
                                }
                            } label: {
                                Label("Remove Exercise", systemImage: "trash")
                            }
                        }
                }
            }
            Section {
                Button { showSaveRoutineAlert = true } label: {
                    Label("Save as Routine", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(BioColor.strength)
                }
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private var hasTopBanner: Bool {
        trainingStore.state.mode == .offline
            || trainingStore.state.mode == .error
            || fitNotes.restTimer != nil
            || fitNotes.statusNotice != nil
    }
}
