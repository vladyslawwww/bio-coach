import BioCoachSync
import Foundation

/// Bridges WatchConnectivity callbacks (which fire before the outbox exists) to the outbox.
actor WatchOutboxRelay {
    private var outbox: WatchSessionOutbox?
    private var onChange: (@Sendable () async -> Void)?

    func attach(outbox: WatchSessionOutbox, onChange: @escaping @Sendable () async -> Void) {
        self.outbox = outbox
        self.onChange = onChange
    }

    func receipt(_ receipt: WatchReceiveReceipt) async {
        guard receipt.confirmsStorage, let id = receipt.sessionID, let outbox else { return }
        await apply { try await outbox.markDelivered(sessionID: id) }
    }

    func transferFailed(_ id: UUID) async {
        guard let outbox else { return }
        await apply { try await outbox.markFailed(sessionID: id) }
    }

    private func apply(_ work: () async throws -> Void) async {
        do {
            try await work()
        } catch {
            // Entry stays in the durable outbox and is retried on the next flush.
            return
        }
        await onChange?()
    }
}

/// Production wiring for the Watch app: file-backed store, WatchConnectivity transport, recorder.
struct WatchServices {
    let store: FileWatchPendingStore
    let outbox: WatchSessionOutbox
    let recorder: WatchSessionRecorder
    let transport: WatchConnectivityTransport
    let relay: WatchOutboxRelay

    static func live() -> Self {
        let base = URL.applicationSupportDirectory.appendingPathComponent("BioCoachWatch", isDirectory: true)
        let store = FileWatchPendingStore(directory: base)
        let relay = WatchOutboxRelay()
        let transport = WatchConnectivityTransport(
            onReceipt: { receipt in Task { await relay.receipt(receipt) } },
            onTransferFailed: { id in Task { await relay.transferFailed(id) } }
        )
        let outbox = WatchSessionOutbox(store: store, transport: transport)
        let recorder = WatchSessionRecorder(store: store, outbox: outbox, clock: { Date() })
        return Self(
            store: store,
            outbox: outbox,
            recorder: recorder,
            transport: transport,
            relay: relay
        )
    }
}
