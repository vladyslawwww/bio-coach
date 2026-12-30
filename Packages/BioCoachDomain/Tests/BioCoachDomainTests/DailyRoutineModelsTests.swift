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
        #expect(throws: DomainValidationError.self) {
            _ = try PillarGoalThresholds(sleepHoursGoal: 1e30)
        }
        #expect(throws: DomainValidationError.self) {
            _ = try PillarGoalThresholds(sleepHoursGoal: 12.04)
        }
        #expect(throws: DomainValidationError.self) {
            let duplicate = try RoutineItem(id: "dup", kind: .weighIn)
            _ = try DailyRoutineConfig(items: [duplicate, duplicate])
        }
        let invalidPayload = """
        {"dailyStepGoal":8000,"sleepHoursGoal":12.04,"proteinTargetRatio":0.85,\
        "hydrationTargetRatio":0.85,"weeklyWorkoutTarget":4,"minimumStrengthWorkingSets":1}
        """
        #expect(throws: DomainValidationError.self) {
            _ = try JSONDecoder().decode(PillarGoalThresholds.self, from: Data(invalidPayload.utf8))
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

    @Test("SupplementSchedule preserves non-empty trimmed notes and drops whitespace-only notes")
    func supplementScheduleNotesTrimming() throws {
        let withNotes = try SupplementSchedule(
            name: "Mg",
            amount: "200",
            unit: "mg",
            scheduledMinuteOfDay: 1200,
            notes: "With dinner"
        )
        let blankNotes = try SupplementSchedule(
            name: "Zn",
            amount: "15",
            unit: "mg",
            scheduledMinuteOfDay: 1200,
            notes: "   "
        )
        #expect(withNotes.notes == "With dinner")
        #expect(blankNotes.notes == nil)
    }

    @Test("Proposal evidenceKey sorts log IDs and mesocycle enters deload on final week")
    func proposalEvidenceKeyAndScheduledDeloadBoundary() throws {
        let now = Date(timeIntervalSince1970: 1_760_000_000)
        let sched = try SupplementSchedule(name: "Mg", amount: "200", unit: "mg", scheduledMinuteOfDay: 1200)
        let idA = UUID(uuidString: "00000000-0000-0000-0000-000000000002") ?? UUID()
        let idB = UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID()
        let proposal = try SupplementChangeProposal(
            currentScheduleID: nil,
            proposedSchedule: sched,
            reason: "Late intake",
            evidence: "2 logs",
            evidenceLogIDs: [idA, idB],
            uncertainty: "Low",
            createdAt: now
        )
        #expect(proposal.evidenceKey == "\(idB.uuidString):\(idA.uuidString)")

        let base = MesocycleEngine.buildPlan(template: .upperLower4x, totalWeeks: 4, createdAt: now)
        let week3 = MesocyclePlan(
            id: base.id,
            name: base.name,
            template: base.template,
            totalWeeks: 4,
            currentWeek: 3,
            nextDayIndex: 0,
            focusMuscles: base.focusMuscles,
            days: base.days,
            createdAt: now
        )
        let deload = MesocycleEngine.advanceWeek(plan: week3, adjustments: [])
        #expect(deload.currentWeek == 4)
        #expect(deload.days.flatMap(\.slots).allSatisfy { $0.targetRIR == 4 })
        let week3Sets = week3.days.flatMap(\.slots).reduce(0) { $0 + $1.targetSets }
        let deloadSets = deload.days.flatMap(\.slots).reduce(0) { $0 + $1.targetSets }
        #expect(deloadSets < week3Sets)
    }
}
