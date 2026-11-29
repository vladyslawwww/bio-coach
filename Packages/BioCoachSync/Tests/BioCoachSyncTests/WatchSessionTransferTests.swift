import BioCoachDomain
import BioCoachSync
import Foundation
import Testing

private let t0 = Date(timeIntervalSince1970: 1_760_000_000)

private func sampleInput(_ name: String = "Bench Press", load: Double = 80, reps: Int = 6) -> WatchSetInput {
    WatchSetInput(
        exerciseName: name,
        loadKg: load,
        reps: reps,
        rir: 2,
        mindMuscleConnection: 4,
        perceivedTension: 5
    )
}

/// Scripted transport: each call pops the next outcome; records every envelope it was asked to send.
private actor ScriptedTransport: WatchSessionTransportProtocol {
    private var script: [Result<WatchTransferOutcome, WatchTransferError>]
    private(set) var sent: [WatchSessionEnvelope] = []

    init(_ script: [Result<WatchTransferOutcome, WatchTransferError>]) {
        self.script = script
    }

    func send(_ envelope: WatchSessionEnvelope) async throws -> WatchTransferOutcome {
        sent.append(envelope)
        guard !script.isEmpty else { return .delivered }
        return try script.removeFirst().get()
    }
}

private struct FailingSink: WatchSessionSinkProtocol {
    func containsSession(id _: UUID) async throws -> Bool {
        false
    }

    func saveSession(_: WorkoutSession) async throws {
        throw WatchCaptureError.invalidPayload
    }
}

@Suite("Watch set capture")
struct WatchCaptureTests {
    @Test("AC-1: draft adds, edits, and deletes sets with domain validation")
    func draftEditing() throws {
        var draft = WatchSessionDraft(startedAt: t0)
        let first = try draft.addSet(sampleInput())
        try draft.addSet(sampleInput("Squat", load: 100))
        try draft.updateSet(id: first.id, with: sampleInput(load: 82.5, reps: 5))
        #expect(draft.sets[0].loadKg == 82.5)
        #expect(draft.sets[0].id == first.id)
        try draft.deleteSet(id: first.id)
        #expect(draft.sets.map(\.exerciseName) == ["Squat"])
        #expect(throws: WatchCaptureError.setNotFound(first.id)) { try draft.deleteSet(id: first.id) }
        #expect(throws: DomainValidationError.self) { try draft.addSet(sampleInput(reps: 0)) }
        #expect(throws: DomainValidationError.self) {
            try draft.addSet(WatchSetInput(
                exerciseName: "X",
                loadKg: 1,
                reps: 1,
                rir: 2,
                mindMuscleConnection: 6,
                perceivedTension: 3
            ))
        }
    }

    @Test("AC-1: form state clamps ranges and snaps crown load to 2.5 kg steps")
    func formState() {
        var form = WatchSetFormState(loadKg: 61)
        #expect(form.loadKg == 60)
        form.adjustLoad(steps: 3)
        #expect(form.loadKg == 67.5)
        form.adjustLoad(steps: -100)
        #expect(form.loadKg == 0)
        form.setReps(999)
        form.setRIR(-4)
        form.setMindMuscleConnection(9)
        form.setPerceivedTension(0)
        #expect(form.reps == 50)
        #expect(form.rir == 0)
        #expect(form.mindMuscleConnection == 5)
        #expect(form.perceivedTension == 1)
    }

    @Test("completing an empty draft is rejected; duration rounds up and has a one-minute floor")
    func completion() throws {
        #expect(throws: WatchCaptureError.emptySession) {
            try WatchSessionDraft(startedAt: t0).completed(endedAt: t0)
        }
        var draft = WatchSessionDraft(startedAt: t0)
        try draft.addSet(sampleInput())
        #expect(try draft.completed(endedAt: t0).session.durationMinutes == 1)
        #expect(try draft.completed(endedAt: t0.addingTimeInterval(61)).session.durationMinutes == 2)
        #expect(try draft.completed(endedAt: t0).session.source == .appleWatch)
    }

    @Test("envelope round-trips and decode rejects tampering and unknown schema")
    func envelopeContract() throws {
        var draft = WatchSessionDraft(startedAt: t0, isMinimumViableSession: true)
        try draft.addSet(sampleInput())
        let envelope = try draft.completed(endedAt: t0.addingTimeInterval(600))
        let data = try envelope.encoded()
        #expect(try WatchSessionEnvelope.decode(data) == envelope)
        #expect(try envelope.encoded() == data)

        let futureSchema = try WatchSessionEnvelope(
            session: envelope.session,
            completedAt: t0,
            schemaVersion: 99
        ).encoded()
        #expect(throws: WatchCaptureError.unsupportedSchema(99)) {
            try WatchSessionEnvelope.decode(futureSchema)
        }
        let tampered = try #require(String(data: data, encoding: .utf8)).replacingOccurrences(
            of: "\"reps\":6",
            with: "\"reps\":-1"
        )
        #expect(throws: WatchCaptureError.invalidPayload) {
            try WatchSessionEnvelope.decode(Data(tampered.utf8))
        }
        #expect(throws: WatchCaptureError.invalidPayload) {
            try WatchSessionEnvelope.decode(Data("nope".utf8))
        }
    }
}

@Suite("Watch local pending sessions and transfer")
struct WatchTransferTests {
    private struct Rig {
        let recorder: WatchSessionRecorder
        let outbox: WatchSessionOutbox
        let store: any WatchPendingStoreProtocol
    }

    private func makeRecorder(
        store: any WatchPendingStoreProtocol = InMemoryWatchPendingStore(),
        transport: any WatchSessionTransportProtocol
    ) -> Rig {
        let outbox = WatchSessionOutbox(store: store, transport: transport)
        let recorder = WatchSessionRecorder(
            store: store,
            outbox: outbox,
            clock: { t0.addingTimeInterval(300) }
        )
        return Rig(recorder: recorder, outbox: outbox, store: store)
    }

    @Test("AC-2: draft survives relaunch and resumes with the same stable session ID")
    func draftResume() async throws {
        let rig = makeRecorder(transport: ScriptedTransport([]))
        let recorder = rig.recorder
        let store = rig.store
        let started = try await recorder.startSession()
        try await recorder.addSet(sampleInput())

        let relaunched = WatchSessionRecorder(
            store: store,
            outbox: WatchSessionOutbox(store: store, transport: ScriptedTransport([])),
            clock: { t0 }
        )
        let resumed = try await relaunched.startSession()
        #expect(resumed.id == started.id)
        #expect(resumed.sets.count == 1)
    }

    @Test("AC-2: disconnected finish keeps the session pending locally and retries on reconnect")
    func offlineThenReconnect() async throws {
        let transport = ScriptedTransport([
            .failure(.counterpartUnavailable),
            .failure(.counterpartUnavailable),
            .success(.delivered),
        ])
        let rig = makeRecorder(transport: transport)
        let recorder = rig.recorder
        let outbox = rig.outbox
        try await recorder.startSession()
        try await recorder.addSet(sampleInput())
        let envelope = try await recorder.finishSession()
        #expect(try await recorder.currentDraft() == nil)

        #expect(try await outbox.flush(now: t0).failed == [envelope.id])
        #expect(try await outbox.flush(now: t0).failed == [envelope.id])
        let entry = try #require(try await outbox.entries().first)
        #expect(entry.attempts == 2)
        #expect(entry.state == .pending)

        #expect(try await outbox.flush(now: t0).delivered == [envelope.id])
        #expect(try await outbox.entries().isEmpty)
    }

    @Test("AC-2: re-enqueue and repeated flush never duplicate; queued entries are not re-sent")
    func idempotentOutbox() async throws {
        let transport = ScriptedTransport([.success(.queued), .success(.queued)])
        let rig = makeRecorder(transport: transport)
        let recorder = rig.recorder
        let outbox = rig.outbox
        try await recorder.startSession()
        try await recorder.addSet(sampleInput())
        let envelope = try await recorder.finishSession()

        try await outbox.enqueue(envelope)
        try await outbox.enqueue(envelope)
        #expect(try await outbox.entries().count == 1)

        #expect(try await outbox.flush(now: t0).queued == [envelope.id])
        #expect(try await outbox.flush(now: t0) == WatchFlushReport())
        try await outbox.enqueue(envelope)
        #expect(try await outbox.entries().first?.state == .queuedWithSystem)
        #expect(await transport.sent.count == 1)

        try await outbox.requeueStale(olderThan: t0.addingTimeInterval(-1))
        #expect(try await outbox.entries().first?.state == .queuedWithSystem)
        try await outbox.requeueStale(olderThan: t0)
        #expect(try await outbox.entries().first?.state == .pending)
        #expect(try await outbox.flush(now: t0).queued == [envelope.id])
        try await outbox.markFailed(sessionID: envelope.id)
        #expect(try await outbox.entries().first?.state == .pending)
        try await outbox.markDelivered(sessionID: envelope.id)
        #expect(try await outbox.entries().isEmpty)
    }

    @Test("reverse state: a pending session can be reopened, edited, and re-finished under the same ID")
    func reopen() async throws {
        let rig = makeRecorder(transport: ScriptedTransport([]))
        let recorder = rig.recorder
        let outbox = rig.outbox
        try await recorder.startSession()
        let draft = try await recorder.addSet(sampleInput())
        let envelope = try await recorder.finishSession()

        let reopened = try await recorder.reopenSession(sessionID: envelope.id)
        #expect(reopened.id == envelope.id)
        try await recorder.deleteSet(id: draft.sets[0].id)
        try await recorder.addSet(sampleInput("Row", load: 60))
        let second = try await recorder.finishSession()
        #expect(second.id == envelope.id)
        #expect(try await outbox.entries().count == 1)
        #expect(try await outbox.entries().first?.envelope.session.sets.first?.exerciseName == "Row")

        _ = try await outbox.flush(now: t0)
        await #expect(throws: WatchCaptureError.entryNotReopenable(envelope.id)) {
            try await recorder.reopenSession(sessionID: envelope.id)
        }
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

    @Test("file store persists draft and outbox atomically across instances")
    func fileStore() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("watch-store-\(UUID().uuidString)")
        defer {
            do { try FileManager.default.removeItem(at: dir) } catch { Issue.record(error) }
        }
        let first = FileWatchPendingStore(directory: dir)
        #expect(try await first.loadDraft() == nil)
        #expect(try await first.loadOutbox().isEmpty)

        var draft = WatchSessionDraft(startedAt: t0)
        try draft.addSet(sampleInput())
        try await first.saveDraft(draft)
        let entry = try WatchOutboxEntry(envelope: draft.completed(endedAt: t0.addingTimeInterval(120)))
        try await first.saveOutbox([entry])

        let second = FileWatchPendingStore(directory: dir)
        #expect(try await second.loadDraft() == draft)
        #expect(try await second.loadOutbox() == [entry])
        try await second.clearDraft()
        #expect(try await second.loadDraft() == nil)
    }
}

@Suite("iPhone receiver")
struct WatchIngestorTests {
    private func payload(id: UUID = UUID()) throws -> (Data, WatchSessionEnvelope) {
        var draft = WatchSessionDraft(id: id, startedAt: t0)
        try draft.addSet(sampleInput())
        let envelope = try draft.completed(endedAt: t0.addingTimeInterval(900))
        return try (envelope.encoded(), envelope)
    }

    @Test("AC-2: duplicates and concurrent deliveries store exactly one session")
    func dedup() async throws {
        let sink = InMemoryWatchSessionSink()
        let ingestor = WatchSessionIngestor(sink: sink)
        let (data, envelope) = try payload()

        let receipts = await withTaskGroup(of: WatchReceiveReceipt.self) { group in
            for _ in 0 ..< 5 {
                group.addTask { await ingestor.receive(data) }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(receipts.filter { $0.status == .accepted }.count == 1)
        let allConfirmed = receipts.allSatisfy(\.confirmsStorage)
        #expect(allConfirmed)
        #expect(await sink.sessions == [envelope.session])
        #expect(await ingestor.receive(data).status == .duplicate)
    }

    @Test("invalid payloads are rejected and storage failures ask for a retry")
    func failures() async throws {
        let ingestor = WatchSessionIngestor(sink: InMemoryWatchSessionSink())
        let rejected = await ingestor.receive(Data("{}".utf8))
        #expect(rejected.status == .rejected)
        #expect(!rejected.confirmsStorage)

        let failing = WatchSessionIngestor(sink: FailingSink())
        let retry = try await failing.receive(payload().0)
        #expect(retry.status == .retryLater)
        #expect(!retry.confirmsStorage)
    }

    @Test("AC-3: end-to-end synthetic retries over a flaky link deliver exactly once")
    func endToEndFlakyLink() async throws {
        let sink = InMemoryWatchSessionSink()
        let ingestor = WatchSessionIngestor(sink: sink)
        let store = InMemoryWatchPendingStore()
        let link = IngestorLink(ingestor: ingestor, dropFirst: 2)
        let outbox = WatchSessionOutbox(store: store, transport: link)
        let recorder = WatchSessionRecorder(
            store: store,
            outbox: outbox,
            clock: { t0.addingTimeInterval(600) }
        )

        try await recorder.startSession()
        try await recorder.addSet(sampleInput())
        let envelope = try await recorder.finishSession()

        for attempt in 1 ... 4 {
            _ = try await outbox.flush(now: t0.addingTimeInterval(Double(attempt)))
        }
        #expect(await sink.sessions.map(\.id) == [envelope.id])
        #expect(try await outbox.entries().isEmpty)
        #expect(await link.attempts == 3)
    }
}

/// Fake link: drops the first N sends (as when unreachable), then forwards to the real ingestor.
private actor IngestorLink: WatchSessionTransportProtocol {
    private let ingestor: WatchSessionIngestor
    private var remainingDrops: Int
    private(set) var attempts = 0

    init(ingestor: WatchSessionIngestor, dropFirst: Int) {
        self.ingestor = ingestor
        remainingDrops = dropFirst
    }

    func send(_ envelope: WatchSessionEnvelope) async throws -> WatchTransferOutcome {
        attempts += 1
        if remainingDrops > 0 {
            remainingDrops -= 1
            throw WatchTransferError.counterpartUnavailable
        }
        let receipt = try await ingestor.receive(envelope.encoded())
        guard receipt.confirmsStorage
        else { throw WatchTransferError.rejectedByReceiver(receipt.status.rawValue) }
        return .delivered
    }
}
