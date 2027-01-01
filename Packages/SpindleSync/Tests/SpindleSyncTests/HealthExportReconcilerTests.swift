import Foundation
import SpindleDomain
import SpindleSync
import Synchronization
import Testing

@Suite("Apple Health export reconciler")
@MainActor
struct HealthExportReconcilerTests {
    private let file = FileManager.default.temporaryDirectory
        .appending(path: "health-exports-\(UUID().uuidString)/ledger.json")
    private let writer = HealthRecordWriterSpy()

    private func water(_ millilitres: Double, id: UUID = UUID()) -> HealthWriteRecord {
        HealthWriteRecord(
            id: id, kind: .water, start: Date(timeIntervalSince1970: 1_800_000_000), value: millilitres
        )
    }

    /// A new reconciler each time proves that state comes from the ledger, not memory.
    private func sync(_ records: [HealthWriteRecord], enabled: Bool = true) async -> Bool {
        await HealthExportReconciler(file: file)
            .reconcile(records: { records }, writer: writer, isEnabled: { enabled })
    }

    @Test("Only workouts logged in Spindle, with sets, are written to Apple Health", arguments: [
        (DataSourceKind.manualEntry, true), (.appleWatch, true), (.appleHealth, false),
    ])
    func exportsOwnWorkouts(source: DataSourceKind, isWritten: Bool) throws {
        let set = try ExerciseSetLog(
            exerciseName: "Row", loadKg: 20, reps: 6, rir: 2, mindMuscleConnection: 4, perceivedTension: 4
        )
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func workout(_ sets: [ExerciseSetLog]) -> WorkoutSession {
            WorkoutSession(startedAt: start, durationMinutes: 30, sets: sets, source: source)
        }
        let record = HealthWriteRecord(workout([set]))
        #expect((record != nil) == isWritten)
        #expect(record.map(\.end) == (isWritten ? start + 1800 : nil))
        #expect(HealthWriteRecord(workout([])) == nil)
    }

    @Test("Creates, skips unchanged, rewrites edits, and deletes removed records")
    func lifecycle() async {
        let first = water(250)
        let edited = water(500, id: first.id)
        #expect(await sync([first]))
        #expect(await sync([first]))
        #expect(await writer.log == ["write 250"])
        #expect(await sync([edited]))
        #expect(await sync([]))
        #expect(await sync([]))
        #expect(await writer.log == ["write 250", "write 500", "delete 500"])
    }

    @Test("A write that was never confirmed is sent again after a restart")
    func retriesUnconfirmedWrite() async {
        let record = water(250)
        await writer.fail(with: .queryFailed("offline"))
        #expect(await sync([record]) == false)
        await writer.fail(with: nil)
        #expect(await sync([record]))
        #expect(await writer.log == ["write 250", "write 250"])
    }

    @Test("A failed deletion stays in the ledger until it succeeds")
    func retriesDeletion() async {
        #expect(await sync([water(250)]))
        await writer.fail(with: .queryFailed("offline"))
        #expect(await sync([]) == false)
        await writer.fail(with: nil)
        #expect(await sync([]))
        #expect(await writer.log == ["write 250", "delete 250", "delete 250"])
    }

    @Test("A declined type is not an error and is written once access is granted")
    func declinedType() async {
        let record = water(250)
        await writer.fail(with: .authorizationDenied)
        #expect(await sync([record]))
        await writer.fail(with: nil)
        #expect(await sync([record]))
        #expect(await sync([record]))
        #expect(await writer.log == ["write 250", "write 250"])
    }

    @Test("A food is written again only when a nutrient it misses is allowed")
    func blockedNutrients() async {
        let record = water(250)
        writer.access.allow(["Energy"], stated: ["Energy", "Iron", "Zinc"])
        #expect(await sync([record]))
        #expect(await sync([record]))
        writer.access.allow([], stated: ["Energy", "Iron", "Zinc"])
        #expect(await sync([record]), "Taking a nutrient away leaves what was written")
        #expect(await writer.log == ["write 250"])
        writer.access.allow(["Energy", "Iron"], stated: ["Energy", "Iron", "Zinc"])
        #expect(await sync([record]))
        #expect(await sync([record]))
        writer.access.allow(["Energy", "Iron", "Zinc"], stated: ["Energy", "Iron", "Zinc"])
        #expect(await sync([record]))
        #expect(await sync([record]))
        #expect(await writer.log == ["write 250", "write 250", "write 250"])
    }

    @Test("A nutrient left behind by an edit or a deletion goes once it is allowed again")
    func nutrientLeftBehind() async {
        let old = water(250)
        let new = water(500, id: old.id)
        writer.access.allow(["Energy", "Iron"], stated: ["Energy", "Iron"])
        #expect(await sync([old]))
        writer.access.allow(["Energy"], stated: ["Energy", "Iron"])
        #expect(await sync([new]))
        writer.access.allow(["Energy"], stated: ["Energy"])
        #expect(await sync([]))
        #expect(await sync([]))
        #expect(await writer.log == ["write 250", "write 500", "delete 500"])
        writer.access.allow(["Energy", "Iron"], stated: ["Energy"])
        #expect(await sync([]))
        #expect(await sync([]))
        #expect(await writer.log == ["write 250", "write 500", "delete 500", "delete 500"])
    }

    @Test("A deleted food that comes back is written again, even with a nutrient still blocked")
    func restoredFood() async {
        let record = water(250)
        writer.access.allow(["Energy"], stated: ["Energy", "Iron"])
        #expect(await sync([record]))
        #expect(await sync([]))
        #expect(await sync([record]))
        #expect(await sync([record]))
        #expect(await writer.log == ["write 250", "delete 250", "write 250"])
    }

    @Test("A food restored after its deletion stopped halfway is written again")
    func restoredAfterInterruption() async {
        let record = water(250)
        writer.access.allow(["Energy"], stated: ["Energy", "Iron"])
        #expect(await sync([record]))
        await writer.fail(with: .queryFailed("offline"))
        #expect(await sync([]) == false)
        await writer.fail(with: nil)
        #expect(await sync([record]))
        #expect(await sync([record]))
        #expect(await writer.log == ["write 250", "delete 250", "write 250"])
    }

    @Test("An edit that stopped halfway does not forget a nutrient only the old food stated")
    func interruptedEdit() async {
        let old = water(250)
        let new = water(500, id: old.id)
        writer.access.allow(["Energy", "Iron"], stated: ["Energy", "Iron"])
        #expect(await sync([old]))
        writer.access.allow(["Energy", "Iron"], stated: ["Energy", "Iron"])
        await writer.fail(with: .queryFailed("offline"))
        #expect(await sync([new]) == false)
        await writer.fail(with: nil)
        writer.access.allow(["Energy"], stated: ["Energy"])
        #expect(await sync([new]))
        #expect(await sync([new]))
        #expect(await writer.log == ["write 250", "write 500", "write 500"])
        writer.access.allow(["Energy", "Iron"], stated: ["Energy"])
        #expect(await sync([new]))
        #expect(await sync([new]))
        #expect(await writer.log.count == 4)
    }

    @Test("Only nutrients that were still allowed during a write or deletion count as done")
    func accessTakenDuringRun() async {
        let record = water(250)
        let access = writer.access
        let both: Set = ["Energy", "Iron"]
        access.allow(both, stated: both)
        await writer.onNextCall { access.allow(["Energy"], stated: both) }
        #expect(await sync([record]))
        #expect(await sync([record]))
        #expect(await writer.log.count == 1)
        access.allow(both, stated: both)
        #expect(await sync([record]))
        #expect(await writer.log.count == 2)
        await writer.onNextCall { access.allow(["Energy"], stated: both) }
        #expect(await sync([]))
        #expect(await sync([]))
        #expect(await writer.log.count == 3)
        access.allow(["Iron"], stated: both)
        #expect(await sync([]))
        access.allow(both, stated: both)
        #expect(await sync([]), "Each half of the deletion counts, whenever it was allowed")
        #expect(await writer.log.count == 4)
    }

    @Test("An edit that drops the only allowed nutrient clears it and waits for the rest")
    func editDropsOnlyAllowedNutrient() async {
        let old = water(250)
        let new = water(500, id: old.id)
        writer.access.allow(["Energy", "Iron"], stated: ["Energy", "Iron"])
        #expect(await sync([old]))
        writer.access.allow(["Iron"], stated: ["Energy"])
        #expect(await sync([new]))
        #expect(await sync([new]))
        #expect(await writer.log == ["write 250", "write 500"])
        writer.access.allow(["Energy", "Iron"], stated: ["Energy"])
        #expect(await sync([new]))
        #expect(await sync([new]))
        #expect(await writer.log == ["write 250", "write 500", "write 500"])
    }

    @Test("Turning export off stops writes and deletions")
    func disabled() async {
        #expect(await sync([water(250)]))
        #expect(await sync([], enabled: false))
        #expect(await writer.log == ["write 250"])
    }

    @Test("An unreadable ledger or record store deletes nothing")
    func failsClosed() async throws {
        #expect(await sync([water(250)]))
        let unreadable = await HealthExportReconciler(file: file).reconcile(
            records: { throw HealthSyncError.queryFailed("locked") }, writer: writer, isEnabled: { true }
        )
        #expect(unreadable == false)
        try Data("broken".utf8).write(to: file)
        #expect(await sync([]) == false)
        #expect(await writer.log == ["write 250"])
    }

    @Test("Years of records are written once each, and a failure in the middle is the only one sent again")
    func manyRecords() async {
        let records = (1 ... 450).map { water(Double($0)) }
        await writer.fail(with: .queryFailed("offline"), for: 300)
        #expect(await sync(records) == false)
        #expect(await writer.log.count == 450)
        await writer.fail(with: nil)
        #expect(await sync(records))
        #expect(await writer.log.count == 451)
        #expect(await writer.log.last == "write 300")
        #expect(await sync([]))
        #expect(await sync([]))
        #expect(await writer.log.count == 901)
    }

    @Test("Turning export off in the middle of a batch keeps what was written") func disabledMidway() async {
        let records = (1 ... 3).map { water(Double($0)) }
        let setting = ExportSetting()
        await writer.onNextCall { await MainActor.run { setting.isOn = false } }
        _ = await HealthExportReconciler(file: file)
            .reconcile(records: { records }, writer: writer, isEnabled: { setting.isOn })
        #expect(await writer.log.count == 1)
        #expect(await sync(records))
        #expect(await writer.log.count == 3)
    }

    @Test("A change that arrives during a run is exported by the same run")
    func changeDuringRun() async {
        let reconciler = HealthExportReconciler(file: file)
        let source = LocalRecords([water(250)])
        await writer.onNextCall {
            await MainActor.run { source.records.append(water(500)) }
            _ = await reconciler.reconcile(
                records: { source.records }, writer: writer, isEnabled: { true }
            )
        }
        #expect(await reconciler.reconcile(
            records: { source.records }, writer: writer, isEnabled: { true }
        ))
        #expect(await writer.log == ["write 250", "write 500"])
    }
}

@MainActor
private final class LocalRecords {
    var records: [HealthWriteRecord]

    init(_ records: [HealthWriteRecord]) {
        self.records = records
    }
}

@MainActor
private final class ExportSetting {
    var isOn = true
}

/// What the user allows, and what every food states.
private final class NutrientAccess: Sendable {
    let state = Mutex((allowed: Set<String>(), stated: Set<String>()))

    func allow(_ nutrients: Set<String>, stated: Set<String>) {
        state.withLock { $0 = (nutrients, stated) }
    }
}

private actor HealthRecordWriterSpy: HealthRecordWriting {
    private(set) var log: [String] = []
    private var error: HealthSyncError?
    private var failingValue: Int?
    private var hook: (@Sendable () async -> Void)?
    nonisolated let access = NutrientAccess()

    nonisolated func allowedNutrients() -> Set<String> {
        access.state.withLock(\.allowed)
    }

    nonisolated func nutrients(in _: HealthWriteRecord) -> Set<String> {
        access.state.withLock(\.stated)
    }

    /// Fails every call, or only those for one value.
    func fail(with error: HealthSyncError?, for value: Int? = nil) {
        self.error = error
        failingValue = value
    }

    func onNextCall(_ hook: @escaping @Sendable () async -> Void) {
        self.hook = hook
    }

    func writeSpindleRecord(_ record: HealthWriteRecord) async throws -> Set<String> {
        try await run("write", record)
    }

    func deleteSpindleRecord(_ record: HealthWriteRecord) async throws -> Set<String> {
        try await run("delete", record)
    }

    private func run(_ change: String, _ record: HealthWriteRecord) async throws -> Set<String> {
        log.append("\(change) \(Int(record.value ?? 0))")
        let pending = hook
        hook = nil
        await pending?()
        try failIfAsked(record)
        return allowedNutrients()
    }

    private func failIfAsked(_ record: HealthWriteRecord) throws {
        if let error, failingValue.map({ $0 == Int(record.value ?? 0) }) ?? true {
            throw error
        }
    }
}
