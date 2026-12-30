import BioCoachDomain
import Foundation
import Testing

@Suite("DailyRoutineModels")
struct DailyRoutineModelsTests {
    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    @Test("Standard daily routine config includes biweekly measurements and all three slots")
    func standardConfigDefaults() {
        let config = DailyRoutineConfig.standard
        #expect(config.morningStartHour == 5)
        #expect(config.daytimeStartHour == 12)
        #expect(config.eveningStartHour == 18)
        #expect(config.measurementCadenceDays == 14)
        #expect(!config.items(for: .morning).isEmpty)
        #expect(!config.items(for: .daytime).isEmpty)
        #expect(!config.items(for: .evening).isEmpty)
        #expect(config.item(kind: .weighIn)?.cadenceDays == 1)
    }

    @Test("Active routine slot follows configured hour boundaries including late-night wrap")
    func activeSlotResolution() throws {
        let config = try DailyRoutineConfig(morningStartHour: 6, daytimeStartHour: 12, eveningStartHour: 19)
        let cal = Self.utcCalendar
        let baseDay = Date(timeIntervalSince1970: 1_760_054_400) // 2025-10-10 00:00 UTC

        func hour(_ hr: Int) -> Date {
            baseDay.addingTimeInterval(Double(hr) * 3600)
        }

        #expect(config.activeSlot(at: hour(2), calendar: cal) == .evening)
        #expect(config.activeSlot(at: hour(5), calendar: cal) == .evening)
        #expect(config.activeSlot(at: hour(6), calendar: cal) == .morning)
        #expect(config.activeSlot(at: hour(11), calendar: cal) == .morning)
        #expect(config.activeSlot(at: hour(12), calendar: cal) == .daytime)
        #expect(config.activeSlot(at: hour(18), calendar: cal) == .daytime)
        #expect(config.activeSlot(at: hour(19), calendar: cal) == .evening)
        #expect(config.activeSlot(at: hour(23), calendar: cal) == .evening)
    }

    @Test("Validation rejects invalid cadences, hour ordering, and thresholds")
    func validationRejectsOutOfRangeValues() {
        #expect(throws: DomainValidationError.self) {
            _ = try RoutineItem(kind: .bodyMeasurements, cadenceDays: 0)
        }
        #expect(throws: DomainValidationError.self) {
            _ = try RoutineItem(kind: .bodyMeasurements, cadenceDays: 91)
        }
        #expect(throws: DomainValidationError.self) {
            _ = try DailyRoutineConfig(morningStartHour: 11, daytimeStartHour: 11, eveningStartHour: 18)
        }
        #expect(throws: DomainValidationError.self) {
            _ = try PillarGoalThresholds(dailyStepGoal: 500)
        }
        #expect(throws: DomainValidationError.self) {
            _ = try PillarGoalThresholds(weeklyWorkoutTarget: 8)
        }
    }

    @Test("Updating routine item cadence and enabled flag round-trips through Codable")
    func updateAndCodableRoundTrip() throws {
        let updated = try DailyRoutineConfig.standard.updatingItem(
            id: RoutineItemKind.bodyMeasurements.rawValue,
            cadenceDays: 21,
            isEnabled: true
        )
        #expect(updated.measurementCadenceDays == 21)

        let archive = DailyRoutineArchive(
            config: updated,
            dayOverrides: [
                "2026-04-01": RoutineDayOverride(
                    dayID: "2026-04-01",
                    completedItemIDs: ["weighIn"],
                    skippedItemIDs: ["caffeineLog", "weighIn"]
                ),
            ]
        )
        let data = try JSONEncoder().encode(archive)
        let decoded = try JSONDecoder().decode(DailyRoutineArchive.self, from: data)
        #expect(decoded == archive)
        // Completed takes precedence over skipped if both are passed.
        #expect(decoded.override(for: "2026-04-01").completedItemIDs == ["weighIn"])
        #expect(decoded.override(for: "2026-04-01").skippedItemIDs == ["caffeineLog"])
    }
}
