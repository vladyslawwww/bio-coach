public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for water and supplement routines.
public protocol WellnessRoutineRepositoryProtocol: Sendable {
    func snapshot() async throws -> WellnessRoutineSnapshot
    func saveWaterRoutine(_ routine: WaterRoutine?) async throws
    func moveRoutineAnchor(id: String, to time: Date) async throws
    func saveSupplementSchedule(_ schedule: SupplementSchedule?) async throws
    func deleteSupplementSchedule(id: UUID) async throws
    func logConfiguredWater(at date: Date) async throws -> WaterIntakeLog
    func logCustomWater(amountMillilitres: Int, at date: Date) async throws -> WaterIntakeLog
    func logScheduledSupplement(id: UUID, at date: Date) async throws -> SupplementIntakeLog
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
        try read()
    }

    public func saveWaterRoutine(_ routine: WaterRoutine?) throws {
        let current = try read()
        try write(WellnessRoutineSnapshot(
            waterRoutine: routine,
            activeSupplementSchedule: current.activeSupplementSchedule,
            pendingProposal: current.pendingProposal,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    public func saveSupplementSchedule(_ schedule: SupplementSchedule?) throws {
        let current = try read()
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: schedule,
            pendingProposal: current.pendingProposal,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    public func deleteSupplementSchedule(id: UUID) throws {
        let current = try read()
        guard current.activeSupplementSchedule?.id == id else { return }
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            pendingProposal: nil,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    public func logConfiguredWater(at date: Date) throws -> WaterIntakeLog {
        let current = try read()
        guard let routine = current.waterRoutine
        else { throw DomainValidationError.waterRoutineNotConfigured }
        let log = try WaterIntakeLog(
            amountMillilitres: routine.bottleAmountMillilitres,
            loggedAt: date,
            entryKind: .configuredBottle
        )
        try append(log, to: current)
        return log
    }

    public func logCustomWater(amountMillilitres: Int, at date: Date) throws -> WaterIntakeLog {
        let current = try read()
        let log = try WaterIntakeLog(
            amountMillilitres: amountMillilitres,
            loggedAt: date,
            entryKind: .customAmount
        )
        try append(log, to: current)
        return log
    }

    public func updateWaterLog(_ log: WaterIntakeLog) throws {
        let current = try read()
        guard current.waterLogs.contains(where: { $0.id == log.id }) else { return }
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: current.activeSupplementSchedule,
            pendingProposal: current.pendingProposal,
            waterLogs: current.waterLogs.map { $0.id == log.id ? log : $0 },
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    public func deleteWaterLog(id: UUID) throws {
        let current = try read()
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: current.activeSupplementSchedule,
            pendingProposal: current.pendingProposal,
            waterLogs: current.waterLogs.filter { $0.id != id },
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    public func restoreWaterLog(_ log: WaterIntakeLog) throws {
        let current = try read()
        guard !current.waterLogs.contains(where: { $0.id == log.id }) else { return }
        try append(log, to: current)
    }

    public func updateSupplementLog(_ log: SupplementIntakeLog) throws {
        let current = try read()
        guard current.supplementLogs.contains(where: { $0.id == log.id }) else { return }
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: current.activeSupplementSchedule,
            pendingProposal: current.pendingProposal,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs.map { $0.id == log.id ? log : $0 },
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    public func deleteSupplementLog(id: UUID) throws {
        let current = try read()
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: current.activeSupplementSchedule,
            pendingProposal: current.pendingProposal,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs.filter { $0.id != id },
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    public func restoreSupplementLog(_ log: SupplementIntakeLog) throws {
        let current = try read()
        guard !current.supplementLogs.contains(where: { $0.id == log.id }) else { return }
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: current.activeSupplementSchedule,
            pendingProposal: current.pendingProposal,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs + [log],
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    public func propose(_ proposal: SupplementChangeProposal) throws {
        let current = try read()
        guard current.activeSupplementSchedule?.id == proposal.currentScheduleID else {
            throw DomainValidationError.staleSupplementProposal
        }
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: current.activeSupplementSchedule,
            pendingProposal: proposal,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    public func approveProposal(id: UUID) throws {
        let current = try read()
        guard let proposal = current.pendingProposal, proposal.id == id else {
            throw DomainValidationError.supplementProposalNotFound
        }
        guard current.activeSupplementSchedule?.id == proposal.currentScheduleID else {
            throw DomainValidationError.staleSupplementProposal
        }
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: proposal.proposedSchedule,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    public func rejectProposal(id: UUID) throws {
        let current = try read()
        guard let proposal = current.pendingProposal, proposal.id == id else {
            throw DomainValidationError.supplementProposalNotFound
        }
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: current.activeSupplementSchedule,
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    private func append(_ log: WaterIntakeLog, to current: WellnessRoutineSnapshot) throws {
        try write(WellnessRoutineSnapshot(
            waterRoutine: current.waterRoutine,
            activeSupplementSchedule: current.activeSupplementSchedule,
            pendingProposal: current.pendingProposal,
            waterLogs: current.waterLogs + [log],
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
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
        let existing = try read().coachMessageReceipts ?? []
        let incoming = snapshot.coachMessageReceipts ?? []
        let mergedReceipts = existing + incoming.filter { incomingReceipt in
            !existing.contains(where: { $0.messageID == incomingReceipt.messageID })
        }
        let durableSnapshot = WellnessRoutineSnapshot(
            waterRoutine: snapshot.waterRoutine,
            activeSupplementSchedule: snapshot.activeSupplementSchedule,
            pendingProposal: snapshot.pendingProposal,
            waterLogs: snapshot.waterLogs,
            supplementLogs: snapshot.supplementLogs,
            pendingPauseProposal: snapshot.pendingPauseProposal,
            routinePause: snapshot.routinePause,
            coachMessageReceipts: mergedReceipts.isEmpty ? nil : mergedReceipts
        )
        guard let file else {
            memory = durableSnapshot
            return
        }
        try JSONFileStorage.write(durableSnapshot, to: file)
    }
}

extension WellnessRoutineRepository {
    public func moveRoutineAnchor(id: String, to time: Date) throws {
        let current = try read()
        try write(WellnessRoutineSnapshot(
            waterRoutine: moved(current.waterRoutine, anchorID: id, to: time),
            activeSupplementSchedule: moved(current.activeSupplementSchedule, anchorID: id, to: time),
            pendingProposal: moved(current.pendingProposal, anchorID: id, to: time),
            waterLogs: current.waterLogs,
            supplementLogs: current.supplementLogs,
            pendingPauseProposal: current.pendingPauseProposal,
            routinePause: current.routinePause
        ))
    }

    private func moved(_ water: WaterRoutine?, anchorID: String, to time: Date) throws -> WaterRoutine? {
        guard let water, water.cue?.anchorID == anchorID else { return water }
        return try WaterRoutine(
            bottleAmountMillilitres: water.bottleAmountMillilitres,
            cue: water.cue?.movingAnchor(to: time)
        )
    }

    private func moved(
        _ schedule: SupplementSchedule?,
        anchorID: String,
        to time: Date
    ) throws -> SupplementSchedule? {
        guard let schedule, schedule.cue?.anchorID == anchorID else { return schedule }
        return try SupplementSchedule(
            id: schedule.id,
            name: schedule.name,
            amount: schedule.amount,
            unit: schedule.unit,
            scheduledMinuteOfDay: schedule.scheduledMinuteOfDay,
            cue: schedule.cue?.movingAnchor(to: time)
        )
    }

    private func moved(
        _ proposal: SupplementChangeProposal?,
        anchorID: String,
        to time: Date
    ) throws -> SupplementChangeProposal? {
        guard
            let proposal,
            let schedule = try moved(proposal.proposedSchedule, anchorID: anchorID, to: time)
        else {
            return proposal
        }
        return try SupplementChangeProposal(
            id: proposal.id,
            currentScheduleID: proposal.currentScheduleID,
            proposedSchedule: schedule,
            reason: proposal.reason,
            evidence: proposal.evidence,
            uncertainty: proposal.uncertainty,
            createdAt: proposal.createdAt
        )
    }
}
