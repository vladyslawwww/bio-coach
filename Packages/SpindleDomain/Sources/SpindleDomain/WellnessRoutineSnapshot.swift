public import Foundation

/// Everything saved about water, caffeine, supplements and routine pauses.
public struct WellnessRoutineSnapshot: Codable, Equatable, Sendable {
    public var waterRoutine: WaterRoutine
    public var waterLogs: [WaterIntakeLog]
    /// In the order they are taken through the day.
    public private(set) var supplements: [SupplementSchedule]
    public var supplementLogs: [SupplementIntakeLog]
    /// Oldest first.
    public private(set) var caffeineLogs: [CaffeineIntakeLog]
    public var caffeinePolicy: CaffeinePolicy
    public var routinePauses: [RoutinePause]

    public init(
        waterRoutine: WaterRoutine = .standard,
        waterLogs: [WaterIntakeLog] = [],
        supplements: [SupplementSchedule] = [],
        supplementLogs: [SupplementIntakeLog] = [],
        caffeineLogs: [CaffeineIntakeLog] = [],
        caffeinePolicy: CaffeinePolicy = .defaultPolicy,
        routinePauses: [RoutinePause] = []
    ) {
        self.waterRoutine = waterRoutine
        self.waterLogs = waterLogs
        self.supplements = supplements.sorted(by: SupplementSchedule.dayOrder)
        self.supplementLogs = supplementLogs
        self.caffeineLogs = caffeineLogs.sorted { $0.loggedAt < $1.loggedAt }
        self.caffeinePolicy = caffeinePolicy
        self.routinePauses = routinePauses
    }

    public func pause(on date: Date, calendar: Calendar) -> RoutinePause? {
        routinePauses.last { $0.covers(date, calendar: calendar) }
    }
}

public extension WellnessRoutineSnapshot {
    /// - Parameter id: Give the tap's own ID when it may arrive twice. The same one again adds nothing.
    mutating func logBottle(id: UUID = UUID(), at date: Date) throws -> WaterIntakeLog {
        if let saved = waterLogs.first(where: { $0.id == id }) {
            return saved
        }
        return try logDrink(
            id: id,
            millilitres: waterRoutine.bottleAmountMillilitres,
            kind: .water,
            at: date
        )
    }

    mutating func logDrink(
        id: UUID = UUID(), millilitres: Int, kind: BeverageKind, at date: Date
    ) throws -> WaterIntakeLog {
        let log = try WaterIntakeLog(
            id: id, amountMillilitres: millilitres, beverageKind: kind, loggedAt: date
        )
        waterLogs.append(log)
        return log
    }

    /// Adds a serving. Adding the same one again changes nothing.
    mutating func saveCaffeine(_ log: CaffeineIntakeLog) {
        caffeineLogs.removeAll { $0.id == log.id }
        caffeineLogs.append(log)
        caffeineLogs.sort { $0.loggedAt < $1.loggedAt }
    }

    mutating func removeCaffeine(id: UUID) {
        caffeineLogs.removeAll { $0.id == id }
    }

    mutating func saveSupplement(_ schedule: SupplementSchedule) {
        supplements.removeAll { $0.id == schedule.id }
        supplements.append(schedule)
        supplements.sort(by: SupplementSchedule.dayOrder)
    }

    mutating func removeSupplement(id: UUID) {
        supplements.removeAll { $0.id == id }
    }

    mutating func logSupplement(id: UUID, at date: Date) throws -> SupplementIntakeLog {
        guard let schedule = supplements.first(where: { $0.id == id }) else {
            throw DomainValidationError.supplementScheduleNotConfigured
        }
        let log = try SupplementIntakeLog(taking: schedule, at: date)
        supplementLogs.append(log)
        return log
    }

    /// Logs every supplement in these slots that has no log yet on that day.
    mutating func logDueSupplements(
        in slots: Set<SupplementTimingSlot>,
        on date: Date,
        calendar: Calendar
    ) throws -> [SupplementIntakeLog] {
        let taken = Set(supplementLogs.filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }
            .map(\.scheduleID))
        let created = try supplements
            .filter { slots.contains($0.timingSlot) && !taken.contains($0.id) }
            .map { try SupplementIntakeLog(taking: $0, at: date) }
        supplementLogs += created
        return created
    }

    /// The minute of the day a supplement is usually taken, when that is steady over the last 30 days
    /// and at least an hour away from its planned time.
    func usualMinute(for supplement: SupplementSchedule, asOf now: Date, calendar: Calendar) -> Int? {
        let recent = supplementLogs.filter {
            $0.scheduleID == supplement.id && $0.loggedAt <= now && $0.loggedAt >= now - 30 * 86400
        }
        let minutes = Dictionary(grouping: recent) { calendar.startOfDay(for: $0.loggedAt) }
            .values
            .compactMap { $0.map(\.loggedAt).max() }
            .map { calendar.component(.hour, from: $0) * 60 + calendar.component(.minute, from: $0) }
            .sorted()
        guard minutes.count >= 3 else { return nil }
        let typical = minutes[minutes.count / 2]
        let steadyDays = minutes.count { abs($0 - typical) <= 30 }
        guard
            steadyDays * 4 >= minutes.count * 3,
            abs(typical - supplement.scheduledMinuteOfDay) >= 60
        else { return nil }
        return typical
    }
}
