public import BioCoachDomain
public import Foundation

/// A disconnectable health source. Disconnecting stops new sync; it never deletes retained records.
public enum HealthSource: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Apple HealthKit (and appleWatch records imported through it).
    case appleHealth
    /// Fitatu nutrition, via Apple HealthKit (`fitatuViaHealthKit`) or CSV import (`fitatuImport`).
    case fitatu

    public var id: String {
        rawValue
    }

    /// `DataSourceKind` values that synchronize new records for this source.
    public var syncedSourceKinds: Set<DataSourceKind> {
        switch self {
        case .appleHealth:
            [.appleHealth]
        case .fitatu:
            [.fitatuViaHealthKit, .fitatuImport]
        }
    }

    /// Whether a record provenance belongs to this source.
    public func includes(_ kind: DataSourceKind) -> Bool {
        syncedSourceKinds.contains(kind)
    }

    /// Human-readable label for health settings.
    public var displayName: String {
        switch self {
        case .appleHealth: "Apple Health"
        case .fitatu: "Fitatu"
        }
    }
}

/// Invalidates snapshots from fetch requests that were in flight when source state changed.
public struct HealthSyncGeneration: Sendable {
    private var value: UInt64 = 0

    public init() {}

    public var current: UInt64 {
        value
    }

    @discardableResult
    public mutating func beginRequest() -> UInt64 {
        value &+= 1
        return value
    }

    public mutating func invalidate() {
        value &+= 1
    }

    public func accepts(_ request: UInt64) -> Bool {
        value == request
    }
}

/// App-level source connection state. `manualEntry` is never a sync source and is unaffected.
public struct HealthSourceConnectionState: Codable, Equatable, Sendable {
    /// Sources the user has disconnected. Records already imported are retained separately.
    public private(set) var disconnectedSources: Set<HealthSource>

    public init(disconnectedSources: Set<HealthSource> = []) {
        self.disconnectedSources = disconnectedSources
    }

    /// Fully connected.
    public static let connected = Self(disconnectedSources: [])

    public func isConnected(_ source: HealthSource) -> Bool {
        !disconnectedSources.contains(source)
    }

    public func isDisconnected(_ source: HealthSource) -> Bool {
        disconnectedSources.contains(source)
    }

    /// Whether new sync should fetch Apple Health data.
    public var shouldFetchAppleHealth: Bool {
        isConnected(.appleHealth)
    }

    /// Whether retained Fitatu history should load and new Fitatu data should sync.
    public var shouldSyncFitatu: Bool {
        isConnected(.fitatu)
    }

    public func disconnecting(_ source: HealthSource) -> Self {
        var copy = self
        copy.disconnectedSources.insert(source)
        return copy
    }

    public func connecting(_ source: HealthSource) -> Self {
        var copy = self
        copy.disconnectedSources.remove(source)
        return copy
    }
}

/// Pure filtering + retention policy for disconnected sources.
public enum HealthSourceSyncPolicy {
    /// Whether new Apple Health snapshots should be fetched.
    public static func shouldFetchAppleHealth(_ state: HealthSourceConnectionState) -> Bool {
        state.shouldFetchAppleHealth
    }

    /// Whether retained Fitatu history should load.
    public static func shouldLoadFitatu(_ state: HealthSourceConnectionState) -> Bool {
        state.shouldSyncFitatu
    }

    /// Whether new Fitatu CSV imports are allowed.
    public static func allowsFitatuImport(_ state: HealthSourceConnectionState) -> Bool {
        state.shouldSyncFitatu
    }

    /// Removes Fitatu-sourced nutrition + workouts from newly fetched snapshots when Fitatu is disconnected.
    /// Non-Fitatu metrics are preserved; retained records are untouched. Never invents data.
    public static func filterIncomingFitatu(
        _ snapshots: [DailyHealthSnapshot],
        state: HealthSourceConnectionState
    ) -> [DailyHealthSnapshot] {
        guard !state.shouldSyncFitatu else { return snapshots }
        return snapshots.map { stripFitatu($0) }
    }

    /// Strips Fitatu provenance from a snapshot, preserving non-Fitatu metrics.
    public static func stripFitatu(_ snapshot: DailyHealthSnapshot) -> DailyHealthSnapshot {
        let nutrition = snapshot.nutrition.flatMap { isFitatu($0.source) ? nil : $0 }
        let workouts = snapshot.workouts.filter { !isFitatu($0.source) }
        return DailyHealthSnapshot(
            id: snapshot.id,
            day: snapshot.day,
            steps: snapshot.steps,
            activeEnergyKcal: snapshot.activeEnergyKcal,
            sleep: snapshot.sleep,
            nutrition: nutrition,
            mood: snapshot.mood,
            workouts: workouts,
            heart: snapshot.heart,
            hasMeasuredSteps: snapshot.hasMeasuredSteps,
            hasMeasuredActiveEnergy: snapshot.hasMeasuredActiveEnergy
        )
    }

    /// Removes Fitatu provenance from an Apple Health snapshot, preserving appleHealth metrics.
    public static func stripFitatuFromAppleHealth(_ snapshot: DailyHealthSnapshot) -> DailyHealthSnapshot {
        stripFitatu(snapshot)
    }

    public static func isFitatu(_ kind: DataSourceKind) -> Bool {
        HealthSource.fitatu.includes(kind)
    }
}

/// Persistence boundary for source connection state. Non-secret local state.
public protocol HealthSourceConnectionStoreProtocol: Sendable {
    func loadState() async throws -> HealthSourceConnectionState
    func setDisconnected(_ source: HealthSource, _ disconnected: Bool) async throws
        -> HealthSourceConnectionState
}

/// Deterministic in-memory connection store for synthetic tests.
public actor InMemoryHealthSourceConnectionStore: HealthSourceConnectionStoreProtocol {
    private var state: HealthSourceConnectionState

    public init(initialState: HealthSourceConnectionState = .connected) {
        state = initialState
    }

    public func loadState() async throws -> HealthSourceConnectionState {
        state
    }

    public func setDisconnected(
        _ source: HealthSource,
        _ disconnected: Bool
    ) async throws -> HealthSourceConnectionState {
        state = disconnected ? state.disconnecting(source) : state.connecting(source)
        return state
    }
}

/// File-backed connection store persisting non-secret disconnected-source state as JSON.
public actor FileHealthSourceConnectionStore: HealthSourceConnectionStoreProtocol {
    private let file: URL
    private var cached: HealthSourceConnectionState?

    public init(file: URL, initialState: HealthSourceConnectionState = .connected) {
        self.file = file
        // Do not seed `cached` with `initialState`; a previously written file must win on reopen.
        cached = nil
        self.initialState = initialState
    }

    private let initialState: HealthSourceConnectionState

    public func loadState() async throws -> HealthSourceConnectionState {
        if let cached {
            return cached
        }
        let state = try read()
        cached = state
        return state
    }

    public func setDisconnected(
        _ source: HealthSource,
        _ disconnected: Bool
    ) async throws -> HealthSourceConnectionState {
        let current = try await loadState()
        let updated = disconnected ? current.disconnecting(source) : current.connecting(source)
        try write(updated)
        cached = updated
        return updated
    }

    private func read() throws -> HealthSourceConnectionState {
        do {
            let data = try Data(contentsOf: file)
            return try JSONDecoder().decode(HealthSourceConnectionState.self, from: data)
        } catch CocoaError.fileReadNoSuchFile {
            return initialState
        }
    }

    private func write(_ state: HealthSourceConnectionState) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let options: Data.WritingOptions
        #if os(iOS)
            options = [.atomic, .completeFileProtection]
        #else
            options = [.atomic]
        #endif
        try JSONEncoder().encode(state).write(to: file, options: options)
    }
}
