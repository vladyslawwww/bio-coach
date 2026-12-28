public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for water and supplement routines.
public protocol WellnessRoutineRepositoryProtocol: Sendable {
    func snapshot() async throws -> WellnessRoutineSnapshot
    func saveWaterRoutine(_ routine: WaterRoutine?) async throws
    func moveRoutineAnchor(id: String, to time: Date) async throws
    func saveSupplementSchedule(_ schedule: SupplementSchedule?) async throws
    func saveAndLogSupplementSchedule(
        _ schedule: SupplementSchedule,
        at date: Date
    ) async throws -> SupplementIntakeLog
    func deleteSupplementSchedule(id: UUID) async throws
    func logConfiguredWater(at date: Date) async throws -> WaterIntakeLog
    func logCustomWater(amountMillilitres: Int, at date: Date) async throws -> WaterIntakeLog
    func logBeverage(
        amountMillilitres: Int,
        kind: BeverageKind,
        at date: Date
    ) async throws -> WaterIntakeLog
    func updateDailyWaterGoal(millilitres: Int) async throws -> WaterRoutine
    func configureWaterGoal(
        bottleAmountMillilitres: Int,
        dailyBottleGoal: Int
    ) async throws -> WaterRoutine
    func logCaffeine(
        milligrams: Int,
        source: CaffeineSource,
        customSourceLabel: String?,
        loggedAt: Date,
        notes: String?
    ) async throws -> CaffeineIntakeLog
    func deleteCaffeineLog(id: UUID) async throws
    func restoreCaffeineLog(_ log: CaffeineIntakeLog) async throws
    func saveCaffeinePolicy(_ policy: CaffeinePolicy) async throws
    func saveSupplementStackItem(_ schedule: SupplementSchedule) async throws
    func deleteSupplementStackItem(id: UUID) async throws
    func logScheduledSupplement(id: UUID, at date: Date) async throws -> SupplementIntakeLog
    func logAllDueSupplements(on date: Date, calendar: Calendar) async throws -> [SupplementIntakeLog]
    func logCoachReportedIntake(
        messageID: UUID,
        waterBottleCount: Int,
        customWaterAmountMillilitres: Int?,
        supplementScheduleID: UUID?,
        at date: Date
    ) async throws -> CoachWellnessLogResult
    func updateWaterLog(_ log: WaterIntakeLog) async throws
    func restoreWaterLog(_ log: WaterIntakeLog) async throws
    func deleteWaterLog(id: UUID) async throws
    func updateSupplementLog(_ log: SupplementIntakeLog) async throws
    func restoreSupplementLog(_ log: SupplementIntakeLog) async throws
    func deleteSupplementLog(id: UUID) async throws
    func propose(_ proposal: SupplementChangeProposal) async throws
    func approveProposal(id: UUID) async throws
    func rejectProposal(id: UUID) async throws
    func proposePause(_ proposal: RoutinePauseProposal) async throws
    func confirmPauseProposal(id: UUID) async throws
    func dismissPauseProposal(id: UUID) async throws
    func endPause(at date: Date) async throws
}

/// Process-wide per-file lock serializing read-modify-write transactions across actor instances.
private final class WellnessFileLockRegistry:
    // SAFETY: Mutable lock dictionary is synchronized by registryLock.
    @unchecked Sendable
{
    static let shared = WellnessFileLockRegistry()
    private let registryLock = NSLock()
    private var locks: [String: NSRecursiveLock] = [:]

    func lock(for file: URL) -> NSRecursiveLock {
        let key = Self.canonicalPath(for: file)
        registryLock.lock()
        defer { registryLock.unlock() }
        if let existing = locks[key] {
            return existing
        }
        let created = NSRecursiveLock()
        locks[key] = created
        return created
    }

    private static func canonicalPath(for file: URL) -> String {
        let standardized = file.standardizedFileURL
        var missing: [String] = []
        var current = standardized
        let fileManager = FileManager.default
        while !fileManager.fileExists(atPath: current.path) {
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            missing.append(current.lastPathComponent)
            current = parent
        }
        var resolved = current.resolvingSymlinksInPath().standardizedFileURL
        for component in missing.reversed() {
            resolved.appendPathComponent(component)
        }
        return resolved.path
    }
}

/// An actor-backed routine archive. Passing `nil` as the file keeps state in memory for tests/previews.
public actor WellnessRoutineRepository: WellnessRoutineRepositoryProtocol {
    private let file: URL?
    private var memory = WellnessRoutineSnapshot()

    public init(file: URL?) {
        self.file = file
    }

    public static var local: WellnessRoutineRepository {
        WellnessRoutineRepository(
            file: URL.applicationSupportDirectory.appending(path: "BioCoach/wellness-routines.json")
        )
    }

    public func snapshot() throws -> WellnessRoutineSnapshot {
        try withFileLock { try read() }
    }

    func withFileLock<T>(_ body: () throws -> T) throws -> T {
        guard let file else { return try body() }
        let fileLock = WellnessFileLockRegistry.shared.lock(for: file)
        fileLock.lock()
        defer { fileLock.unlock() }
        return try body()
    }

    func read() throws -> WellnessRoutineSnapshot {
        guard let file else { return memory }
        do {
            return try JSONDecoder().decode(WellnessRoutineSnapshot.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return WellnessRoutineSnapshot()
        }
    }

    func write(_ snapshot: WellnessRoutineSnapshot) throws {
        let current = try read()
        let existing = current.coachMessageReceipts ?? []
        let incoming = snapshot.coachMessageReceipts ?? []
        let existingDismissals = current.dismissedSupplementProposalKeys ?? []
        let incomingDismissals = snapshot.dismissedSupplementProposalKeys ?? []
        let mergedReceipts = existing + incoming.filter { incomingReceipt in
            !existing.contains(where: { $0.messageID == incomingReceipt.messageID })
        }
        let durableSnapshot = WellnessRoutineSnapshot(
            waterRoutine: snapshot.waterRoutine,
            activeSupplementSchedule: snapshot.activeSupplementSchedule,
            supplementStack: snapshot.supplementStack ?? current.supplementStack,
            pendingProposal: snapshot.pendingProposal,
            waterLogs: snapshot.waterLogs,
            supplementLogs: snapshot.supplementLogs,
            caffeineLogs: snapshot.caffeineLogs ?? current.caffeineLogs,
            caffeinePolicy: snapshot.caffeinePolicy ?? current.caffeinePolicy,
            pendingPauseProposal: snapshot.pendingPauseProposal,
            routinePause: snapshot.routinePause,
            coachMessageReceipts: mergedReceipts.isEmpty ? nil : mergedReceipts,
            dismissedSupplementProposalKeys: Array(Set(existingDismissals + incomingDismissals)).sorted()
        )
        guard let file else {
            memory = durableSnapshot
            return
        }
        try JSONFileStorage.write(durableSnapshot, to: file)
    }
}
