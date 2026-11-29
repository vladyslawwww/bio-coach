public import BioCoachDomain
public import Foundation

public enum WatchReceiveStatus: String, Codable, Equatable, Sendable {
    /// Session stored for the first time.
    case accepted
    /// Session ID already stored; nothing written. The Watch may drop its copy.
    case duplicate
    /// Payload invalid. Retrying the same payload will never succeed.
    case rejected
    /// Local storage failed. The Watch must keep the session and retry.
    case retryLater
}

/// Receipt the iPhone returns for every payload. `accepted` and `duplicate` both mean "safe to delete on
/// Watch".
public struct WatchReceiveReceipt: Codable, Equatable, Sendable {
    public let sessionID: UUID?
    public let status: WatchReceiveStatus
    public let reason: String?

    public init(sessionID: UUID?, status: WatchReceiveStatus, reason: String? = nil) {
        self.sessionID = sessionID
        self.status = status
        self.reason = reason
    }

    public var confirmsStorage: Bool {
        status == .accepted || status == .duplicate
    }

    public func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    public static func decode(_ data: Data) throws -> Self {
        try JSONDecoder().decode(Self.self, from: data)
    }
}

/// iPhone-side persistence boundary. The training slice implements it over its workout repository,
/// so this package never depends on a concrete store.
public protocol WatchSessionSinkProtocol: Sendable {
    func containsSession(id: UUID) async throws -> Bool
    func saveSession(_ session: WorkoutSession) async throws
}

/// Independent iPhone receiver interface. Wire any transport to `receive(_:)`.
public protocol WatchSessionReceiving: Sendable {
    func receive(_ payload: Data) async -> WatchReceiveReceipt
}

/// Validates, de-duplicates by session ID, and stores Watch sessions. Concurrent deliveries of the
/// same session (live message plus queued user info) can never double-write.
public actor WatchSessionIngestor: WatchSessionReceiving {
    private let sink: any WatchSessionSinkProtocol
    private var inFlight: [UUID: Task<WatchReceiveReceipt, Never>] = [:]

    public init(sink: any WatchSessionSinkProtocol) {
        self.sink = sink
    }

    public func receive(_ payload: Data) async -> WatchReceiveReceipt {
        let envelope: WatchSessionEnvelope
        do {
            envelope = try WatchSessionEnvelope.decode(payload)
        } catch {
            return WatchReceiveReceipt(sessionID: nil, status: .rejected, reason: "invalid payload")
        }
        let id = envelope.id
        if let pending = inFlight[id] {
            let receipt = await pending.value
            return receipt.confirmsStorage ? WatchReceiveReceipt(sessionID: id, status: .duplicate) : receipt
        }
        let pending = Task { await store(envelope) }
        inFlight[id] = pending
        defer { inFlight.removeValue(forKey: id) }
        return await pending.value
    }

    private func store(_ envelope: WatchSessionEnvelope) async -> WatchReceiveReceipt {
        let id = envelope.id
        do {
            if try await sink.containsSession(id: id) {
                return WatchReceiveReceipt(sessionID: id, status: .duplicate)
            }
            try await sink.saveSession(envelope.session)
            return WatchReceiveReceipt(sessionID: id, status: .accepted)
        } catch {
            return WatchReceiveReceipt(sessionID: id, status: .retryLater, reason: "storage failed")
        }
    }
}

/// In-memory sink for tests, previews, and parent wiring spikes.
public actor InMemoryWatchSessionSink: WatchSessionSinkProtocol {
    public private(set) var sessions: [WorkoutSession] = []

    public init() {}

    public func containsSession(id: UUID) async throws -> Bool {
        sessions.contains { $0.id == id }
    }

    public func saveSession(_ session: WorkoutSession) async throws {
        sessions.append(session)
    }
}
