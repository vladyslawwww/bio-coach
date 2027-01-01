public import Foundation

/// Takes in what the Watch sends. The iPhone is often locked in a pocket then and cannot save, so
/// anything that fails is kept and tried again after unlocking.
public actor WatchInbox {
    struct Content: Codable, Equatable {
        var sessions: [Data] = []
        var actions: [WatchAction] = []
        /// Every tap seen lately, so a second delivery is ignored.
        var seen: [UUID] = []
    }

    private static let remembered = 200

    private let file: URL
    private let receiver: any WatchSessionReceiving
    private let perform: @Sendable (WatchAction) async throws -> Void
    private let onPerformed: @Sendable () async -> Void
    private var content: Content?
    private var isRetrying = false

    /// - Parameters:
    ///   - perform: Only saves. It can run twice for one tap when the app is ended in between.
    ///   - onPerformed: Called once the saved taps are confirmed, to show them everywhere.
    public init(
        file: URL,
        receiver: any WatchSessionReceiving,
        perform: @escaping @Sendable (WatchAction) async throws -> Void,
        onPerformed: @escaping @Sendable () async -> Void
    ) {
        self.file = file
        self.receiver = receiver
        self.perform = perform
        self.onPerformed = onPerformed
    }

    /// Taps that are saved, oldest first. Read this before the records, so none is missing from them.
    public func confirmed() throws -> [UUID] {
        let content = try load()
        let held = Set(content.actions.map(\.id))
        return content.seen.filter { !held.contains($0) }
    }

    /// Only keeps the tap, so the Watch gets a quick answer. Call `performHeld()` next. Throws when even
    /// keeping it failed, so the Watch sends it again.
    public func receive(_ action: WatchAction) throws {
        var next = try load()
        guard !next.seen.contains(action.id) else { return }
        next.seen = (next.seen + [action.id]).suffix(Self.remembered)
        next.actions.append(action)
        try save(next)
    }

    public func receiveSession(_ payload: Data) async -> WatchReceiveReceipt {
        let receipt = await receiver.receive(payload)
        guard receipt.status == .retryLater else { return receipt }
        do {
            var next = try load()
            if !next.sessions.contains(payload) {
                next.sessions.append(payload)
                try save(next)
            }
        } catch {
            // The Watch keeps its copy until it gets a receipt that confirms storage.
            return receipt
        }
        return receipt
    }

    /// Call after unlocking. Returns receipts for the sessions that are safe now.
    public func retry() async -> [WatchReceiveReceipt] {
        do {
            _ = try load()
        } catch {
            // Before the first unlock nothing can be read. The next unlock tries again.
            return []
        }
        await performHeld()
        var receipts: [WatchReceiveReceipt] = []
        for payload in content?.sessions ?? [] {
            let receipt = await receiver.receive(payload)
            guard receipt.status != .retryLater else { continue }
            receipts.append(receipt)
            update { $0.sessions.removeAll { $0 == payload } }
        }
        return receipts
    }

    /// Carries out kept taps in order. Stops at the first that cannot be saved yet.
    public func performHeld() async {
        guard !isRetrying else { return }
        isRetrying = true
        defer { isRetrying = false }
        // Another tap can arrive while the last ones are being shown.
        while await performEach() {
            await onPerformed()
        }
    }

    /// - Returns: Whether anything was saved.
    private func performEach() async -> Bool {
        var didPerform = false
        while let action = content?.actions.first {
            do {
                try await perform(action)
            } catch { break }
            update { $0.actions.removeAll { $0.id == action.id } }
            didPerform = true
        }
        return didPerform
    }

    private func update(_ change: (inout Content) -> Void) {
        guard var next = content else { return }
        change(&next)
        content = next
        do {
            try save(next)
        } catch {
            // Memory is right. The file follows with the next change.
            return
        }
    }

    private func load() throws -> Content {
        if let content {
            return content
        }
        let loaded = FileManager.default.fileExists(atPath: file.path)
            ? try JSONDecoder().decode(Content.self, from: Data(contentsOf: file))
            : Content()
        content = loaded
        return loaded
    }

    private func save(_ next: Content) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        // Readable while locked, unlike the records themselves.
        try JSONEncoder().encode(next).write(
            to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
        content = next
    }
}
