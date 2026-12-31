import SwiftUI

extension FitNotesTrainView {
    var exerciseListBody: some View {
        List {
            Section {
                dateSwitcher
                if groups.isEmpty {
                    emptyDay
                } else {
                    sessionProgress
                }
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 0, trailing: 24))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            if hasTopBanner {
                Section { statusBanners }
                    .listRowInsets(EdgeInsets(top: 4, leading: 24, bottom: 8, trailing: 24))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            Section {
                ForEach(groups) { group in
                    exerciseRow(group)
                        .listRowInsets(EdgeInsets(top: 10, leading: 24, bottom: 10, trailing: 24))
                        .listRowBackground(Color.clear)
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
                                Label("Remove exercise", systemImage: "trash")
                            }
                        }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    /// Working sets done and planned for one exercise. Without a plan, whatever is logged is the plan.
    private func sets(in group: FitNotesExerciseGroup) -> (done: Int, planned: Int) {
        (group.workingSetCount, max(1, group.targetSets ?? group.workingSetCount))
    }

    private var sessionProgress: some View {
        SpindleSetProgress(
            done: groups.reduce(0) { $0 + sets(in: $1).done },
            planned: groups.reduce(0) { $0 + max(sets(in: $1).done, sets(in: $1).planned) }
        )
        .padding(.vertical, BioSpacing.sm)
    }

    private var hasTopBanner: Bool {
        trainingStore.state.mode == .offline
            || trainingStore.state.mode == .error
            || fitNotes.restTimer != nil
            || fitNotes.statusNotice != nil
    }
}
