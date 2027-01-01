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

    private var sessionProgress: some View {
        SpindleSetProgress(
            done: groups.reduce(0) { $0 + $1.workingSetCount },
            planned: plannedSets
        )
        .padding(.vertical, SpindleSpacing.sm)
    }

    /// `nil` unless a routine planned at least one exercise. Unplanned exercises count as they are logged.
    private var plannedSets: Int? {
        guard groups.contains(where: { $0.targetSets != nil }) else { return nil }
        return groups.reduce(0) { $0 + max($1.workingSetCount, $1.targetSets ?? 0) }
    }

    private var hasTopBanner: Bool {
        trainingStore.state.mode == .offline
            || trainingStore.state.mode == .error
            || RestTimerCenter.shared.timer != nil
            || fitNotes.statusNotice != nil
    }
}
