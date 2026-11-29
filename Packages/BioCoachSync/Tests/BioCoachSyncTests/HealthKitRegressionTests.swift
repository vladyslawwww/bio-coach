import BioCoachDomain
import Foundation
import Testing

// WHITEBOX: Verify HealthKit DST sleep windows, mixed nutrition provenance, and retryable backend errors
@testable import BioCoachSync

#if canImport(HealthKit)
    import HealthKit
#endif

@Suite("HealthKit DST, Nutrition Provenance & Retryable Error Regressions")
struct HealthKitRegressionTests {
    @Test("AC-1: Warsaw spring-forward DST keeps civil 18:00 sleep windows contiguous without overlap")
    func sleepQuerySpringForwardDSTContiguous() throws {
        let warsaw = try makeCalendar("Europe/Warsaw")
        let mar28 = try makeDayStart(calendar: warsaw, year: 2026, month: 3, day: 28)
        let mar29 = try makeDayStart(calendar: warsaw, year: 2026, month: 3, day: 29)
        let mar30 = try makeDayStart(calendar: warsaw, year: 2026, month: 3, day: 30)

        let winMar28 = HealthKitSleepQuery.attributionWindow(for: mar28, calendar: warsaw)
        let winMar29 = HealthKitSleepQuery.attributionWindow(for: mar29, calendar: warsaw)
        let winMar30 = HealthKitSleepQuery.attributionWindow(for: mar30, calendar: warsaw)
        #expect(winMar28.end == winMar29.start)
        #expect(winMar29.end == winMar30.start)
        #expect(warsaw.component(.hour, from: winMar29.start) == 18)
        #expect(warsaw.component(.hour, from: winMar29.end) == 18)
        #expect(abs(winMar29.end.timeIntervalSince(winMar29.start) - 23 * 3600) < 1)

        let eveningNap = SleepSampleInterval(
            startDate: winMar29.end.addingTimeInterval(15 * 60),
            endDate: winMar29.end.addingTimeInterval(45 * 60),
            stage: .asleepCore
        )
        #expect(
            HealthKitSleepQuery.computeSleepRecord(from: [eveningNap], wakeDayStart: mar29, calendar: warsaw)
                == nil
        )
        #expect(
            HealthKitSleepQuery.computeSleepRecord(from: [eveningNap], wakeDayStart: mar30, calendar: warsaw)
                != nil
        )
    }

    @Test("AC-1: Warsaw fall-back DST keeps civil 18:00 sleep windows contiguous without gap")
    func sleepQueryFallBackDSTContiguous() throws {
        let warsaw = try makeCalendar("Europe/Warsaw")
        let oct24 = try makeDayStart(calendar: warsaw, year: 2026, month: 10, day: 24)
        let oct25 = try makeDayStart(calendar: warsaw, year: 2026, month: 10, day: 25)
        let oct26 = try makeDayStart(calendar: warsaw, year: 2026, month: 10, day: 26)

        let winOct24 = HealthKitSleepQuery.attributionWindow(for: oct24, calendar: warsaw)
        let winOct25 = HealthKitSleepQuery.attributionWindow(for: oct25, calendar: warsaw)
        let winOct26 = HealthKitSleepQuery.attributionWindow(for: oct26, calendar: warsaw)
        #expect(winOct24.end == winOct25.start)
        #expect(winOct25.end == winOct26.start)
        #expect(warsaw.component(.hour, from: winOct25.start) == 18)
        #expect(warsaw.component(.hour, from: winOct25.end) == 18)
        #expect(abs(winOct25.end.timeIntervalSince(winOct25.start) - 25 * 3600) < 1)

        let lateAfternoonNap = SleepSampleInterval(
            startDate: winOct25.end.addingTimeInterval(-45 * 60),
            endDate: winOct25.end.addingTimeInterval(-15 * 60),
            stage: .asleepCore
        )
        let oct25Record = try #require(
            HealthKitSleepQuery.computeSleepRecord(
                from: [lateAfternoonNap],
                wakeDayStart: oct25,
                calendar: warsaw
            )
        )
        #expect(abs(oct25Record.durationHours - 0.5) < 0.001)
    }

    @Test("AC-1: HealthKitNutritionQuery keeps Fitatu protein + Apple Health calories with exact provenance")
    func nutritionQueryMixedFitatuAndAppleHealthProvenance() throws {
        let mixed = [
            NutritionSampleRecord(
                kind: .proteinGrams,
                value: 145,
                sourceBundleIdentifier: "com.fitatu.tracker",
                sourceName: "Fitatu"
            ),
            NutritionSampleRecord(
                kind: .caloriesKcal,
                value: 600,
                sourceBundleIdentifier: "com.apple.Health",
                sourceName: "Health"
            ),
        ]
        let merged = try #require(HealthKitNutritionQuery.selectPreferredNutrition(from: mixed))
        #expect(merged.measuredCaloriesKcal == 600)
        #expect(merged.caloriesSource == .appleHealth)
        #expect(merged.measuredProteinGrams == 145)
        #expect(merged.proteinSource == .fitatuViaHealthKit)
        #expect(merged.measuredCarbsGrams == nil)
        #expect(merged.measuredFatGrams == nil)
        #expect(merged.isMixedSource)
        #expect(merged.hasFitatuNutrients)
        #expect(merged.source == .appleHealth)
    }

    @Test("AC-1: HealthKitNutritionQuery separates macro-only missing nutrients from genuine measured zero")
    func nutritionQueryMacroOnlyMissingVsGenuineZero() throws {
        let macroOnly = [
            NutritionSampleRecord(
                kind: .proteinGrams,
                value: 145,
                sourceBundleIdentifier: "com.fitatu.tracker",
                sourceName: "Fitatu"
            ),
            NutritionSampleRecord(
                kind: .carbsGrams,
                value: 210,
                sourceBundleIdentifier: "com.fitatu.tracker",
                sourceName: "Fitatu"
            ),
        ]
        let partialFitatu = try #require(HealthKitNutritionQuery.selectPreferredNutrition(from: macroOnly))
        #expect(partialFitatu.source == .fitatuViaHealthKit)
        #expect(partialFitatu.measuredCaloriesKcal == nil)
        #expect(partialFitatu.measuredProteinGrams == 145)
        #expect(partialFitatu.measuredCarbsGrams == 210)
        #expect(partialFitatu.measuredFatGrams == nil)

        let zeroSamples = [
            NutritionSampleRecord(
                kind: .caloriesKcal,
                value: 0,
                sourceBundleIdentifier: "com.fitatu.tracker",
                sourceName: "Fitatu"
            ),
            NutritionSampleRecord(
                kind: .proteinGrams,
                value: 0,
                sourceBundleIdentifier: "com.fitatu.tracker",
                sourceName: "Fitatu"
            ),
        ]
        let zeroNutrition = try #require(HealthKitNutritionQuery.selectPreferredNutrition(from: zeroSamples))
        #expect(zeroNutrition.measuredCaloriesKcal == 0)
        #expect(zeroNutrition.caloriesSource == .fitatuViaHealthKit)
        #expect(zeroNutrition.measuredProteinGrams == 0)
        #expect(zeroNutrition.proteinSource == .fitatuViaHealthKit)
        #expect(zeroNutrition.measuredCarbsGrams == nil)
        #expect(zeroNutrition.measuredFatGrams == nil)
    }

    #if canImport(HealthKit)
        @Test("AC-1: AppleHealthKitDataSource treats HKError.errorNoData as missing without failing")
        func appleHealthKitNoDataDoesNotError() async throws {
            let laCalendar = try makeCalendar("America/Los_Angeles")
            let instant = Date(timeIntervalSince1970: 1_760_068_800)
            let dayStart = laCalendar.startOfDay(for: instant)

            let noDataSource = AppleHealthKitDataSource(
                backend: makeUniformErrorBackend(dayStart: dayStart, error: HKError(.errorNoData)),
                calendar: laCalendar
            )
            #expect(try await noDataSource.fetchSnapshots(from: instant, to: instant).isEmpty)
        }

        @Test("AC-1: AppleHealthKitDataSource surfaces locked-store failures as queryFailed")
        func appleHealthKitLockedStoreThrowsQueryFailed() async throws {
            let laCalendar = try makeCalendar("America/Los_Angeles")
            let instant = Date(timeIntervalSince1970: 1_760_068_800)
            let dayStart = laCalendar.startOfDay(for: instant)
            let locked = HKError(.errorDatabaseInaccessible)

            let lockedSource = AppleHealthKitDataSource(
                backend: makeUniformErrorBackend(dayStart: dayStart, error: locked),
                calendar: laCalendar
            )
            var didThrowQueryFailed = false
            do {
                _ = try await lockedSource.fetchSnapshots(from: instant, to: instant)
            } catch HealthSyncError.queryFailed {
                didThrowQueryFailed = true
            }
            #expect(didThrowQueryFailed)
        }

        @Test("AC-1: AppleHealthKitDataSource preserves partial readings on partialSyncFailed")
        func appleHealthKitPartialRetryableFailurePreservesAvailableMetrics() async throws {
            let laCalendar = try makeCalendar("America/Los_Angeles")
            let instant = Date(timeIntervalSince1970: 1_760_068_800)
            let dayStart = laCalendar.startOfDay(for: instant)
            let locked = HKError(.errorDatabaseInaccessible)

            let partialBackend = StubHealthKitBackend(
                isHealthDataAvailable: true,
                authRequestStatus: .unnecessary,
                stepResults: [dayStart: .success(0.0)],
                energyResults: [dayStart: .failure(locked)],
                heartResults: [
                    dayStart: .success(
                        HeartQueryOutput(metrics: HeartMetrics(restingHeartRateBpm: 53.0))
                    ),
                ],
                nutritionResults: [
                    dayStart: .success(
                        NutritionQueryOutput(
                            samples: [
                                NutritionSampleRecord(
                                    kind: .proteinGrams,
                                    value: 140,
                                    sourceBundleIdentifier: "com.fitatu.tracker",
                                    sourceName: "Fitatu"
                                ),
                            ]
                        )
                    ),
                ]
            )
            let partialSource = AppleHealthKitDataSource(backend: partialBackend, calendar: laCalendar)
            var partialSnapshot: DailyHealthSnapshot?
            do {
                _ = try await partialSource.fetchSnapshots(from: instant, to: instant)
            } catch let HealthSyncError.partialSyncFailed(snapshots, _) {
                partialSnapshot = snapshots.first
            }
            let recovered = try #require(partialSnapshot)
            #expect(recovered.measuredSteps == 0)
            #expect(recovered.measuredActiveEnergyKcal == nil)
            #expect(recovered.restingHeartRateBpm == 53.0)
            #expect(recovered.nutrition?.measuredProteinGrams == 140)
            #expect(recovered.nutrition?.measuredCaloriesKcal == nil)
        }

        private func makeUniformErrorBackend(dayStart: Date, error: any Error) -> StubHealthKitBackend {
            StubHealthKitBackend(
                isHealthDataAvailable: true,
                authRequestStatus: .unnecessary,
                stepResults: [dayStart: .failure(error)],
                energyResults: [dayStart: .failure(error)],
                sleepResults: [dayStart: .failure(error)],
                heartResults: [dayStart: .failure(error)],
                nutritionResults: [dayStart: .failure(error)]
            )
        }
    #endif

    private func makeCalendar(_ identifier: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: identifier))
        return calendar
    }

    private func makeDayStart(calendar: Calendar, year: Int, month: Int, day: Int) throws -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: 0, minute: 0)
        return try #require(calendar.date(from: components))
    }
}
