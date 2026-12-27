import BioCoachDomain
import BioCoachSync
import SwiftUI

struct WatchRootView: View {
    @State private var model: WatchLoggerModel

    init(model: WatchLoggerModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    if model.draft == nil {
                        idleContent
                    } else {
                        captureContent
                    }
                    if let message = model.errorMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("biocoach.watch.error")
                    }
                    SyncStatusRow(state: model.syncState) {
                        Task { await model.retrySync() }
                    }
                }
                .padding(.horizontal, 4)
            }
            .navigationTitle("Bio-Coach")
        }
        .task { await model.start() }
    }

    private var idleContent: some View {
        VStack(spacing: 8) {
            Text("Ready to log sets")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("biocoach.watch.ready")
            Button("Start session") { Task { await model.startSession(minimumViable: false) } }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("biocoach.watch.startSession")
            Button("Quick session (MVS)") { Task { await model.startSession(minimumViable: true) } }
                .accessibilityIdentifier("biocoach.watch.startMinimumViableSession")
            if model.lastFinishedSessionID != nil {
                Button("Undo finish") { Task { await model.undoFinish() } }
                    .accessibilityIdentifier("biocoach.watch.undoFinish")
            }
        }
    }

    @ViewBuilder
    private var captureContent: some View {
        SetFormView(model: model)
        if let draft = model.draft {
            SetListView(sets: draft.sets, editingID: model.editingSetID, model: model)
            Button("Finish session (\(draft.sets.count))") { Task { await model.finishSession() } }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(draft.sets.isEmpty)
                .accessibilityIdentifier("biocoach.watch.finishSession")
            Button("Discard draft", role: .destructive) { Task { await model.discardDraft() } }
                .accessibilityIdentifier("biocoach.watch.discardDraft")
        }
    }
}

private struct SetFormView: View {
    @Bindable var model: WatchLoggerModel

    var body: some View {
        VStack(spacing: 8) {
            Picker("Exercise", selection: $model.form.exerciseName) {
                ForEach(WatchLoggerModel.exerciseNames, id: \.self) { Text($0).tag($0) }
            }
            .accessibilityIdentifier("biocoach.watch.exercise")

            Stepper(
                "\(formatLoad(model.form.loadKg)) kg",
                value: Binding(get: { model.form.loadKg }, set: { model.form.setLoad($0) }),
                in: 0 ... WatchSetFormState.maxLoadKg,
                step: WatchSetFormState.loadStepKg
            )
            .accessibilityIdentifier("biocoach.watch.load")

            Stepper(
                "\(model.form.reps) reps",
                value: Binding(get: { model.form.reps }, set: { model.form.setReps($0) }),
                in: 1 ... WatchSetFormState.maxReps
            )
            .accessibilityIdentifier("biocoach.watch.reps")

            Stepper(
                "RIR \(model.form.rir)",
                value: Binding(get: { model.form.rir }, set: { model.form.setRIR($0) }),
                in: 0 ... 5
            )
            .accessibilityIdentifier("biocoach.watch.rir")

            Picker("Technique", selection: $model.form.technique) {
                ForEach(SetTechnique.allCases) { item in
                    Text(item.displayName).tag(item)
                }
            }
            .accessibilityIdentifier("biocoach.watch.technique")

            RatingRow(
                title: "MMC",
                value: model.form.mindMuscleConnection,
                identifier: "biocoach.watch.mmc"
            ) {
                model.form.setMindMuscleConnection($0)
            }
            RatingRow(
                title: "Tension",
                value: model.form.perceivedTension,
                identifier: "biocoach.watch.tension"
            ) {
                model.form.setPerceivedTension($0)
            }

            Button(model.editingSetID == nil ? "Save set" : "Update set") { Task { await model.saveSet() } }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("biocoach.watch.saveSet")
            if model.editingSetID != nil {
                Button("Cancel edit") { model.cancelEditing() }
                    .accessibilityIdentifier("biocoach.watch.cancelEdit")
            }
        }
    }
}

private struct RatingRow: View {
    let title: String
    let value: Int
    let identifier: String
    let onSelect: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(title) \(value)/5").font(.footnote)
            HStack(spacing: 2) {
                ForEach(1 ... 5, id: \.self) { rating in
                    Button("\(rating)") { onSelect(rating) }
                        .buttonStyle(.bordered)
                        .tint(rating == value ? .accentColor : .gray)
                        .frame(minHeight: 36)
                        .accessibilityIdentifier("\(identifier).\(rating)")
                }
            }
        }
    }
}

private struct SetListView: View {
    let sets: [ExerciseSetLog]
    let editingID: UUID?
    let model: WatchLoggerModel

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(sets.enumerated()), id: \.element.id) { index, set in
                HStack {
                    Button {
                        model.beginEditing(set)
                    } label: {
                        VStack(alignment: .leading) {
                            Text("#\(index + 1) \(set.exerciseName)").font(.footnote.bold())
                            Text(
                                "\(formatLoad(set.loadKg)) kg × \(set.reps) · RIR \(set.rir)"
                            )
                            .font(.caption2)
                        }
                    }
                    .tint(set.id == editingID ? .accentColor : .gray)
                    .accessibilityIdentifier("biocoach.watch.set.\(index)")
                    Button(role: .destructive) {
                        Task { await model.deleteSet(id: set.id) }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .frame(width: 40)
                    .accessibilityLabel("Delete set \(index + 1)")
                    .accessibilityIdentifier("biocoach.watch.deleteSet.\(index)")
                }
            }
        }
    }
}

private struct SyncStatusRow: View {
    let state: WatchSyncState
    let retry: () -> Void

    var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case let .pending(count):
            VStack(spacing: 4) {
                Label(
                    "\(count) saved on watch, waiting for iPhone",
                    systemImage: "arrow.triangle.2.circlepath"
                )
                .font(.caption2)
                .accessibilityIdentifier("biocoach.watch.syncPending")
                Button("Retry sync", action: retry)
                    .accessibilityIdentifier("biocoach.watch.retrySync")
            }
        case .synced:
            Label("Synced to iPhone", systemImage: "checkmark.circle")
                .font(.caption2)
                .foregroundStyle(.green)
                .accessibilityIdentifier("biocoach.watch.syncDone")
        }
    }
}

private func formatLoad(_ kg: Double) -> String {
    kg.formatted(.number.precision(.fractionLength(0 ... 1)))
}
