import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

@Suite("Saved water, caffeine and supplements")
struct WellnessRoutineRepositoryTests {
    private let noon = Date(timeIntervalSince1970: 1_760_000_000)

    private func withFile(_ body: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "wellness-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try await body(folder.appending(path: "wellness.json"))
        try FileManager.default.removeItem(at: folder)
    }

    @Test("Every kind of record survives reopening")
    func reopening() async throws {
        try await withFile { file in
            let now = noon
            let creatine = try SupplementSchedule(
                name: "Creatine", amount: "5", unit: "g", scheduledMinuteOfDay: 480
            )
            let coffee = try CaffeineIntakeLog(milligrams: 130, source: .doubleEspresso, loggedAt: now)
            let pause = try RoutinePause(firstDay: now, lastDay: now + 7 * 86400)
            let saved = try await WellnessRoutineRepository(file: file).update { records in
                records.waterRoutine = try WaterRoutine(bottleAmountMillilitres: 650, dailyBottleGoal: 4)
                records.caffeinePolicy = try CaffeinePolicy(dailyLimitMg: 300, cutoffMinuteOfDay: 840)
                records.routinePauses = [pause]
                records.saveSupplement(creatine)
                records.saveCaffeine(coffee)
                _ = try records.logBottle(at: now)
                _ = try records.logSupplement(id: creatine.id, at: now)
                return records
            }
            let reopened = try await WellnessRoutineRepository(file: file).snapshot()
            #expect(reopened == saved)
            #expect(reopened.waterLogs.map(\.amountMillilitres) == [650])
            #expect(reopened.routinePauses == [pause])
            #expect(reopened.caffeinePolicy.dailyLimitMg == 300)
        }
    }

    @Test("A change that fails part of the way saves nothing")
    func failedChange() async throws {
        let repository = WellnessRoutineRepository(file: nil)
        let now = noon
        await #expect(throws: DomainValidationError.self) {
            try await repository.update { records in
                _ = try records.logBottle(at: now)
                _ = try records.logSupplement(id: UUID(), at: now)
            }
        }
        #expect(try await repository.snapshot() == WellnessRoutineSnapshot())
    }

    @Test("A damaged file is an error, never an empty history")
    func damagedFile() async throws {
        try await withFile { file in
            try Data("{".utf8).write(to: file)
            let repository = WellnessRoutineRepository(file: file)
            await #expect(throws: (any Error).self) { try await repository.snapshot() }
            await #expect(throws: (any Error).self) { try await repository.update { _ in } }
            #expect(try Data(contentsOf: file) == Data("{".utf8))
        }
    }

    @Test("The app and a widget finishing supplements together log each one once")
    func simultaneousSupplements() async throws {
        try await withFile { file in
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .gmt
            let day = noon
            let utc = calendar
            let creatine = try SupplementSchedule(
                name: "Creatine", amount: "5", unit: "g", scheduledMinuteOfDay: 480, timingSlot: .morning
            )
            let app = WellnessRoutineRepository(file: file)
            let widget = WellnessRoutineRepository(file: file)
            try await app.update { $0.saveSupplement(creatine) }
            async let first = app.update {
                try $0.logDueSupplements(in: [.morning], on: day, calendar: utc)
            }
            async let second = widget.update {
                try $0.logDueSupplements(in: [.morning], on: day, calendar: utc)
            }
            let logged = try await first + second
            #expect(logged.count == 1)
            #expect(try await app.snapshot().supplementLogs == logged)
        }
    }
}
