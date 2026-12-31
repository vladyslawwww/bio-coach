import BioCoachDomain
import BioCoachSync
import SwiftUI

struct WatchRootView: View {
    @State private var model: WatchLoggerModel
    @State private var asksToDiscard = false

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
                            .foregroundStyle(SpindleColor.ink)
                            .accessibilityIdentifier("biocoach.watch.error")
                    }
                    SyncStatusRow(state: model.syncState) {
                        Task { await model.retrySync() }
                    }
                }
                .padding(.horizontal, 4)
            }
            .navigationTitle(model.draft == nil ? "Spindle" : "Training")
            .containerBackground(SpindleColor.ground, for: .navigation)
        }
        .tint(SpindleColor.ink)
        .task { await model.start() }
    }

    private func discardTitle(_ count: Int) -> String {
        count == 1 ? "Discard 1 set? This cannot be undone." : "Discard \(count) sets? This cannot be undone."
    }

    private var idleContent: some View {
        VStack(spacing: 8) {
            SpindleMark.logo
                .frame(height: 60)
                .accessibilityHidden(true)
            Text("Ready to log sets")
                .font(.footnote)
                .foregroundStyle(SpindleColor.inkMuted)
                .accessibilityIdentifier("biocoach.watch.ready")
            Button("Start training") { Task { await model.startSession(minimumViable: false) } }
                .buttonStyle(WatchPrimaryButtonStyle())
                .accessibilityIdentifier("biocoach.watch.startSession")
            Button("Short session") { Task { await model.startSession(minimumViable: true) } }
                .accessibilityIdentifier("biocoach.watch.startMinimumViableSession")
            if model.lastFinishedSessionID != nil {
                Button("Undo finish") { Task { await model.undoFinish() } }
                    .accessibilityIdentifier("biocoach.watch.undoFinish")
            }
        }
    }

    @ViewBuilder
    private var captureContent: some View {
        if let draft = model.draft {
            Text(draft.sets.count == 1 ? "1 set logged" : "\(draft.sets.count) sets logged")
                .font(SpindleType.display(.title3))
        }
        SetFormView(model: model)
        if let draft = model.draft {
            SetListView(sets: draft.sets, editingID: model.editingSetID, model: model)
            Button("Finish training") { Task { await model.finishSession() } }
                .disabled(draft.sets.isEmpty)
                .accessibilityIdentifier("biocoach.watch.finishSession")
            Button("Discard", role: .destructive) {
                if draft.sets.isEmpty {
                    Task { await model.discardDraft() }
                } else {
                    asksToDiscard = true
                }
            }
            .tint(.red)
            .accessibilityIdentifier("biocoach.watch.discardDraft")
            .confirmationDialog(discardTitle(draft.sets.count), isPresented: $asksToDiscard) {
                Button("Discard", role: .destructive) { Task { await model.discardDraft() } }
            }
        }
    }
}

/// Dark text on ink. The system's prominent style would put white text on it.
struct WatchPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(SpindleColor.ground)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(SpindleColor.ink, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
