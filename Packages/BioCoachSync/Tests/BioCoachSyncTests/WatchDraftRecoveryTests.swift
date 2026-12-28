import BioCoachSync
import Foundation
import Testing

struct WatchDraftRecoveryTests {
    private let t0 = Date(timeIntervalSince1970: 1_760_000_000)

    private struct Rig {
        let recorder: WatchSessionRecorder
        let outbox: WatchSessionOutbox
        let store: any WatchPendingStoreProtocol
    }

    private func makeRecorder(
        store: any WatchPendingStoreProtocol = InMemoryWatchPendingStore(),
        transport: ScriptedTransport
    ) -> Rig {
        let outbox = WatchSessionOutbox(store: store, transport: transport)
        let date = t0
        let recorder = WatchSessionRecorder(store: store, outbox: outbox, clock: { date })
        return Rig(recorder: recorder, outbox: outbox, store: store)
    }

    @Test("AC-2: a failed draft write preserves the pending session")
    func failedReopenPreservesPendingSession() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("watch-reopen-\(UUID().uuidString)")
        defer {
            do { try FileManager.default.removeItem(at: dir) } catch { Issue.record(error) }
        }
        let store = FileWatchPendingStore(directory: dir)
        let rig = makeRecorder(store: store, transport: ScriptedTransport([]))
        try await rig.recorder.startSession()
        try await rig.recorder.addSet(sampleInput())
        let envelope = try await rig.recorder.finishSession()

        try FileManager.default.createDirectory(
            at: dir.appendingPathComponent("watch-draft.json"),
            withIntermediateDirectories: false
        )
        await #expect(throws: (any Error).self) {
            try await rig.recorder.reopenSession(sessionID: envelope.id)
        }
        #expect(try await rig.outbox.entries().map(\.id) == [envelope.id])
    }

    @Test("AC-2: discarding a reopened draft does not send an interrupted outbox entry")
    func discardInterruptedReopen() async throws {
        let transport = ScriptedTransport([])
        let rig = makeRecorder(transport: transport)
        try await rig.recorder.startSession()
        let draft = try await rig.recorder.addSet(sampleInput())
        _ = try await rig.recorder.finishSession()
        try await rig.store.saveDraft(draft)

        try await rig.recorder.discardDraft()
        _ = try await rig.outbox.flush(now: t0)

        #expect(try await rig.recorder.currentDraft() == nil)
        #expect(try await rig.outbox.entries().isEmpty)
        #expect(await transport.sent.isEmpty)
    }
}
