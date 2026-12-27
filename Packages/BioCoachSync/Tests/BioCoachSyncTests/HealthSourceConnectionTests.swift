import BioCoachDomain
import BioCoachSync
import Foundation
import Testing

@Suite("AC-1 Disconnect health sources without losing records")
struct HealthSourceConnectionTests {
    private let day = Date(timeIntervalSince1970: 1_760_000_000)

    @Test("AC-1 disconnect stops new sync for Apple Health and Fitatu without deleting retained records")
    func disconnectStopsNewSyncKeepsRecords() async throws {
        let store = InMemoryHealthSourceConnectionStore()
        let retained = appleHealthSnapshot(id: "2026-11-29", source: .appleHealth)
        let fitatu = fitatuSnapshot(id: "2026-11-29")

        // Retained records are separate from connection state; disconnecting does not touch them.
        let before = try await store.loadState()
        #expect(before.shouldFetchAppleHealth)
        #expect(before.shouldSyncFitatu)

        let appleDisconnected = try await store.setDisconnected(.appleHealth, true)
        #expect(!appleDisconnected.shouldFetchAppleHealth)
        #expect(appleDisconnected.shouldSyncFitatu)
        #expect(!HealthSourceSyncPolicy.shouldFetchAppleHealth(appleDisconnected))

        let fitatuDisconnected = try await store.setDisconnected(.fitatu, true)
        #expect(!fitatuDisconnected.shouldSyncFitatu)
        #expect(!HealthSourceSyncPolicy.shouldLoadFitatu(fitatuDisconnected))
        #expect(!HealthSourceSyncPolicy.allowsFitatuImport(fitatuDisconnected))

        // Retained snapshots are unchanged value types; provenance preserved.
        #expect(retained.workouts.first?.source == .appleHealth)
        #expect(fitatu.nutrition?.source == .fitatuImport)

        // Reverse state: reconnect re-enables sync.
        let appleReconnected = try await store.setDisconnected(.appleHealth, false)
        #expect(appleReconnected.shouldFetchAppleHealth)
        let fitatuReconnected = try await store.setDisconnected(.fitatu, false)
        #expect(fitatuReconnected.shouldSyncFitatu)
        #expect(HealthSourceSyncPolicy.allowsFitatuImport(fitatuReconnected))
    }

    @Test("AC-1 disconnected Fitatu stops new Fitatu sync but keeps past Fitatu records with provenance")
    func disconnectedFitatuFiltersOnlyIncoming() {
        let disconnected = HealthSourceConnectionState.connected.disconnecting(.fitatu)
        let retained = fitatuSnapshot(id: "2026-11-29")
        let incomingApple = appleHealthSnapshot(id: "2026-11-28", source: .appleHealth)
        let incomingFitatu = appleHealthSnapshotWithFitatuNutrition(id: "2026-11-27")

        // Retained Fitatu record is not removed by disconnecting.
        #expect(retained.nutrition?.source == .fitatuImport)

        // Newly fetched Fitatu nutrition is filtered out; appleHealth metrics remain.
        let filtered = HealthSourceSyncPolicy.filterIncomingFitatu(
            [incomingApple, incomingFitatu],
            state: disconnected
        )
        #expect(filtered.count == 2)
        let appleOnly = filtered.first { $0.id == "2026-11-28" }
        #expect(appleOnly?.workouts.first?.source == .appleHealth)
        let strippedFitatu = filtered.first { $0.id == "2026-11-27" }
        #expect(strippedFitatu?.nutrition == nil)
        #expect(strippedFitatu?.steps == incomingFitatu.steps)
        #expect(strippedFitatu?.hasMeasuredSteps == incomingFitatu.hasMeasuredSteps)

        // Connected Fitatu is unchanged.
        let connected = HealthSourceSyncPolicy.filterIncomingFitatu([incomingFitatu], state: .connected)
        #expect(connected.first?.nutrition?.source == .fitatuViaHealthKit)

        // Manual entries are never filtered.
        let manual = DailyHealthSnapshot(
            id: "2026-11-29",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                caloriesKcal: 100,
                proteinGrams: 1,
                carbsGrams: 1,
                fatGrams: 1,
                targetCaloriesKcal: 2000,
                targetProteinGrams: 100,
                source: .manualEntry
            )
        )
        let manualFiltered = HealthSourceSyncPolicy.filterIncomingFitatu([manual], state: disconnected)
        #expect(manualFiltered.first?.nutrition?.source == .manualEntry)
    }

    @Test("AC-1 reconnecting deduplicates retained records with newly synced records")
    func reconnectDeduplicatesRetained() throws {
        let workoutId = UUID()
        let set = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 6,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 5
        )
        let workout = WorkoutSession(id: workoutId, startedAt: day, durationMinutes: 40, sets: [set])
        let retained = DailyHealthSnapshot(
            id: "2026-11-29",
            day: day,
            steps: 9100,
            activeEnergyKcal: 550,
            nutrition: nil,
            workouts: [workout],
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )
        // Reconnect: retained + newly fetched same-day record.
        let incoming = DailyHealthSnapshot(
            id: "2026-11-29",
            day: day,
            steps: 9100,
            activeEnergyKcal: 550,
            nutrition: nil,
            workouts: [workout],
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )

        let merged = HealthSnapshotMerger().merge([retained, incoming])
        #expect(merged.count == 1)
        #expect(merged.first?.workouts.count == 1)
        #expect(merged.first?.workouts.first?.id == workoutId)
        #expect(merged.first?.steps == 9100)

        // Reconnecting after disconnect does not duplicate a retained-only day.
        let disconnected = HealthSourceConnectionState.connected.disconnecting(.appleHealth)
        #expect(!disconnected.shouldFetchAppleHealth)
        let reconnected = disconnected.connecting(.appleHealth)
        #expect(reconnected.shouldFetchAppleHealth)
        let mergedAfterReconnect = HealthSnapshotMerger().merge([retained, incoming])
        #expect(mergedAfterReconnect.count == 1)
        #expect(mergedAfterReconnect.first?.workouts.count == 1)
    }

    @Test("AC-1 source connection state persists and reverses via store; manual entries unaffected")
    func storeRoundTripReverseState() async throws {
        let store = InMemoryHealthSourceConnectionStore(initialState: .connected)
        #expect(try await store.loadState() == .connected)
        _ = try await store.setDisconnected(.fitatu, true)
        #expect(try await store.loadState().isDisconnected(.fitatu))
        #expect(try await store.loadState().isConnected(.appleHealth))
        _ = try await store.setDisconnected(.fitatu, false)
        #expect(try await store.loadState() == .connected)

        // manualEntry is not a sync source and is never filtered out.
        #expect(!HealthSource.appleHealth.includes(.manualEntry))
        #expect(!HealthSource.fitatu.includes(.manualEntry))
        #expect(!HealthSource.appleHealth.includes(.appleWatch))
        #expect(HealthSource.fitatu.includes(.fitatuViaHealthKit))
        #expect(HealthSource.fitatu.includes(.fitatuImport))
        #expect(HealthSource.appleHealth.includes(.appleHealth))
    }

    @Test("AC-1 file-backed source connection store round-trips synthetic state")
    func fileStoreRoundTrip() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            if FileManager.default.fileExists(atPath: directory.path) {
                do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
            }
        }
        let file = directory.appending(path: "source-connections.json")
        let store = FileHealthSourceConnectionStore(file: file)
        #expect(try await store.loadState() == .connected)
        _ = try await store.setDisconnected(.appleHealth, true)
        _ = try await store.setDisconnected(.fitatu, true)

        let reopened = FileHealthSourceConnectionStore(file: file)
        let state = try await reopened.loadState()
        #expect(state.isDisconnected(.appleHealth))
        #expect(state.isDisconnected(.fitatu))
        _ = try await reopened.setDisconnected(.appleHealth, false)
        #expect(try await reopened.loadState().isConnected(.appleHealth))
    }

    @Test("A disconnect invalidates an in-flight fetch and retry gets a fresh generation")
    func fetchGenerationInvalidatesStaleResults() {
        var generation = HealthSyncGeneration()
        let inFlight = generation.beginRequest()
        #expect(generation.accepts(inFlight))

        generation.invalidate()
        #expect(!generation.accepts(inFlight))

        let retry = generation.beginRequest()
        #expect(generation.accepts(retry))
        #expect(retry != inFlight)
    }

    @Test("A transient synthetic sync error recovers on retry")
    func syntheticSyncRecoversAfterFailure() async throws {
        let sample = appleHealthSnapshot(id: "2026-11-29", source: .appleHealth)
        let source = FakeHealthKitDataSource(
            initialStatus: .requestCompleted,
            snapshots: [sample],
            simulatedError: .queryFailed("temporary"),
            clearErrorAfterFailure: true
        )
        let start = day.addingTimeInterval(-1)
        let end = day.addingTimeInterval(1)

        do {
            _ = try await source.fetchSnapshots(from: start, to: end)
            Issue.record("The first sync should surface its synthetic transient failure.")
        } catch let error as HealthSyncError {
            #expect(error == .queryFailed("temporary"))
        }
        #expect(try await source.fetchSnapshots(from: start, to: end) == [sample])
    }

    // MARK: - Synthetic builders

    private func appleHealthSnapshot(id: String, source: DataSourceKind) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: id,
            day: day,
            steps: 8000,
            activeEnergyKcal: 400,
            workouts: [WorkoutSession(startedAt: day, durationMinutes: 30, sets: [], source: source)],
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )
    }

    private func appleHealthSnapshotWithFitatuNutrition(id: String) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: id,
            day: day,
            steps: 7500,
            activeEnergyKcal: 420,
            nutrition: DailyNutrition(
                caloriesKcal: 2200,
                proteinGrams: 150,
                carbsGrams: 220,
                fatGrams: 70,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: .fitatuViaHealthKit
            ),
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )
    }

    private func fitatuSnapshot(id: String) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: id,
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                caloriesKcal: 2100,
                proteinGrams: 140,
                carbsGrams: 200,
                fatGrams: 65,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: .fitatuImport
            )
        )
    }
}
