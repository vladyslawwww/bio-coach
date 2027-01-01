public import Foundation

public struct BodyMassSample: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let weightKg: Double
    public let recordedAt: Date
    public let source: DataSourceKind

    public init(id: UUID, weightKg: Double, recordedAt: Date, source: DataSourceKind) throws {
        guard weightKg.isFinite, weightKg > 0 else { throw DomainValidationError.invalidBodyMeasurement }
        self.id = id
        self.weightKg = weightKg
        self.recordedAt = recordedAt
        self.source = source
    }
}

/// A user-configured check-in schedule; weekdays use Calendar's 1...7 convention.
public struct MeasurementCheckInSchedule: Codable, Equatable, Sendable {
    public let weekdays: Set<Int>
    public let minuteOfDay: Int
    public let includesProgressPhoto: Bool
    public let cadenceDays: Int?

    public init(
        weekdays: Set<Int>, minuteOfDay: Int, includesProgressPhoto: Bool = true, cadenceDays: Int? = nil
    ) throws {
        guard
            !weekdays.isEmpty, weekdays.allSatisfy({ (1 ... 7).contains($0) }),
            cadenceDays.map({ (1 ... 90).contains($0) }) != false
        else {
            throw DomainValidationError.invalidMeasurementSchedule
        }
        guard (0 ..< 1440).contains(minuteOfDay) else {
            throw DomainValidationError.invalidScheduledMinute(minuteOfDay)
        }
        self.weekdays = weekdays
        self.minuteOfDay = minuteOfDay
        self.includesProgressPhoto = includesProgressPhoto
        self.cadenceDays = cadenceDays
    }

    public func isScheduled(on date: Date, calendar: Calendar = .current) -> Bool {
        weekdays.contains(calendar.component(.weekday, from: date))
    }
}

/// A timestamped reading retains the source needed to explain overlapping weigh-ins.
public struct BodyMeasurementReading: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let checkInID: UUID
    public let kind: BodyMeasurementKind
    public let value: Double
    public let recordedAt: Date
    public let source: DataSourceKind
    public let tapeMethod: BodyFatTapeMethod?

    public init(
        id: UUID = UUID(),
        checkInID: UUID,
        kind: BodyMeasurementKind,
        value: Double,
        recordedAt: Date,
        source: DataSourceKind,
        tapeMethod: BodyFatTapeMethod? = nil
    ) throws {
        guard kind.accepts(value) else { throw DomainValidationError.invalidBodyMeasurement }
        self.id = id
        self.checkInID = checkInID
        self.kind = kind
        self.value = value
        self.recordedAt = recordedAt
        self.source = source
        self.tapeMethod = kind == .bodyFatPercent ? tapeMethod : nil
    }
}

public struct MeasurementCheckIn: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let scheduledAt: Date
    public let readings: [BodyMeasurementReading]
    public let progressPhotoIDs: [UUID]
    public let skippedPhoto: Bool
    public let completedAt: Date?

    public init(
        id: UUID = UUID(),
        scheduledAt: Date,
        readings: [BodyMeasurementReading] = [],
        progressPhotoIDs: [UUID] = [],
        skippedPhoto: Bool = false,
        completedAt: Date? = nil
    ) {
        self.id = id
        self.scheduledAt = scheduledAt
        self.readings = readings
        self.progressPhotoIDs = progressPhotoIDs
        self.skippedPhoto = skippedPhoto
        self.completedAt = completedAt
    }
}

/// Readings remain intact while each check-in contributes at most one value per measurement kind.
public struct MeasurementCheckInSnapshot: Codable, Equatable, Sendable {
    public let schedule: MeasurementCheckInSchedule?
    public let checkIns: [MeasurementCheckIn]

    public init(
        schedule: MeasurementCheckInSchedule? = nil,
        checkIns: [MeasurementCheckIn] = []
    ) {
        self.schedule = schedule
        self.checkIns = checkIns
    }

    public func selectedTrend(for kind: BodyMeasurementKind) -> [BodyMeasurementReading] {
        checkIns.sorted { $0.scheduledAt < $1.scheduledAt }.compactMap { checkIn in
            let readings = checkIn.readings.filter { $0.kind == kind }
            guard !readings.isEmpty else { return nil }
            return readings.first(where: { $0.source == .manualEntry })
                ?? readings.max { ($0.recordedAt, $0.id.uuidString) < ($1.recordedAt, $1.id.uuidString) }
        }
    }

    /// One representative weigh-in per day for statistics. Prefers a manual entry, then the latest.
    public func dailyWeighIns(through referenceDate: Date, calendar: Calendar) -> [BodyMeasurementReading] {
        let sorted = selectedTrend(for: .weight).filter { $0.recordedAt <= referenceDate }
        let days = Dictionary(grouping: sorted) { calendar.startOfDay(for: $0.recordedAt) }

        func priority(_ reading: BodyMeasurementReading) -> (Int, Date) {
            (reading.source == .manualEntry ? 1 : 0, reading.recordedAt)
        }
        return days.keys.sorted().compactMap { day in
            days[day]?.max { lhs, rhs in
                let left = priority(lhs)
                let right = priority(rhs)
                return left == right ? lhs.id.uuidString < rhs.id.uuidString : left < right
            }
        }
    }
}

/// Metadata only. Image bytes are stored by the local photo repository and never enter model requests.
public struct ProgressPhotoReference: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let checkInID: UUID
    public let capturedAt: Date

    public init(id: UUID = UUID(), checkInID: UUID, capturedAt: Date) {
        self.id = id
        self.checkInID = checkInID
        self.capturedAt = capturedAt
    }
}
