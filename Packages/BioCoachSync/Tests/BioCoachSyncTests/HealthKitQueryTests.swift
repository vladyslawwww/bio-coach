import BioCoachDomain
import Foundation
import Testing

// WHITEBOX: Verify internal HealthKit sleep/nutrition aggregation and adapter backend seams
@testable import BioCoachSync

#if canImport(HealthKit)
    import HealthKit

    private final actor StubHealthKitBackend: HealthKitBackendProtocol {
        nonisolated let isHealthDataAvailable: Bool
        private var authRequestStatus: HKAuthorizationRequestStatus
        private var stepResults: [Date: Result<Double?, any Error>]
        private var energyResults: [Date: Result<Double?, any Error>]
        private var sleepResults: [Date: Result<[SleepSampleInterval], any Error>]
        private var heartResults: [Date: HeartMetrics?]
        private var nutritionResults: [Date: [NutritionSampleRecord]]

        init(
            isHealthDataAvailable: Bool = true,
            authRequestStatus: HKAuthorizationRequestStatus = .shouldRequest,
            stepResults: [Date: Result<Double?, any Error>] = [:],
            energyResults: [Date: Result<Double?, any Error>] = [:],
            sleepResults: [Date: Result<[SleepSampleInterval], any Error>] = [:],
            heartResults: [Date: HeartMetrics?] = [:],
            nutritionResults: [Date: [NutritionSampleRecord]] = [:]
        ) {
            self.isHealthDataAvailable = isHealthDataAvailable
            self.authRequestStatus = authRequestStatus
            self.stepResults = stepResults
            self.energyResults = energyResults
            self.sleepResults = sleepResults
            self.heartResults = heartResults
            self.nutritionResults = nutritionResults
        }

        func authorizationRequestStatus(
            readTypes _: Set<HKObjectType>
        ) async throws -> HKAuthorizationRequestStatus {
            authRequestStatus
        }

        func requestAuthorization(readTypes _: Set<HKObjectType>) async throws {
            authRequestStatus = .unnecessary
        }

        func queryStepCount(start: Date, end _: Date) async throws -> Double? {
            guard let result = stepResults[start] else { return nil }
            return try result.get()
        }

        func queryActiveEnergy(start: Date, end _: Date) async throws -> Double? {
            guard let result = energyResults[start] else { return nil }
            return try result.get()
        }

        func querySleepSamples(
            wakeDayStart: Date,
            calendar _: Calendar
        ) async throws -> [SleepSampleInterval] {
            guard let result = sleepResults[wakeDayStart] else { return [] }
            return try result.get()
        }

        func strengthSessions(start _: Date, end _: Date) async throws -> [WorkoutSession] {
            []
        }

        func deleteBioCoachWorkout(id _: UUID, sourceBundleIdentifier _: String) async throws -> Bool {
            false
        }

        func queryHeartMetrics(start: Date, end _: Date) async -> HeartMetrics? {
            heartResults[start].flatMap(\.self)
        }

        func queryNutritionSamples(start: Date, end _: Date) async -> [NutritionSampleRecord] {
            nutritionResults[start] ?? []
        }
    }
#endif

@Suite("HealthKit Sleep, Nutrition & Adapter Queries")
struct HealthKitQueryTests {
    @Test("AC-1: HealthKitSleepQuery handles overnight sleep, excludes inBed/awake, and merges overlaps")
    func sleepQueryOvernightInBedAndOverlaps() throws {
        let (calendar, wakeDayStart) = try makeUTCWakeDay()
        let samples = makeOvernightMixedSleepSamples(wakeDayStart: wakeDayStart)

        let record = try #require(
            HealthKitSleepQuery.computeSleepRecord(
                from: samples,
                wakeDayStart: wakeDayStart,
                calendar: calendar
            )
        )
        // Merged asleep duration: 2.5h (22:30..01:00) + 4.5h (02:00..06:30) = 7.0h, bedtime 22:30.
        #expect(abs(record.durationHours - 7.0) < 0.001)
        #expect(abs(record.bedtimeHour24 - 22.5) < 0.001)
    }

    @Test("AC-1: HealthKitSleepQuery uses 24h+ bedtime after midnight and ignores non-asleep samples")
    func sleepQueryPostMidnightAndNonAsleepOnly() throws {
        let (calendar, wakeDayStart) = try makeUTCWakeDay()
        let postMidnight = [
            SleepSampleInterval(
                startDate: wakeDayStart.addingTimeInterval(0.5 * 3600),
                endDate: wakeDayStart.addingTimeInterval(6.5 * 3600),
                stage: .asleepCore
            ),
        ]
        let lateRecord = try #require(
            HealthKitSleepQuery.computeSleepRecord(
                from: postMidnight,
                wakeDayStart: wakeDayStart,
                calendar: calendar
            )
        )
        #expect(abs(lateRecord.durationHours - 6.0) < 0.001)
        #expect(abs(lateRecord.bedtimeHour24 - 24.5) < 0.001)

        let nonAsleepOnly = [
            SleepSampleInterval(
                startDate: wakeDayStart.addingTimeInterval(-1.5 * 3600),
                endDate: wakeDayStart.addingTimeInterval(6.5 * 3600),
                stage: .inBed
            ),
            SleepSampleInterval(
                startDate: wakeDayStart.addingTimeInterval(1.0 * 3600),
                endDate: wakeDayStart.addingTimeInterval(2.0 * 3600),
                stage: .awake
            ),
            SleepSampleInterval(
                startDate: wakeDayStart.addingTimeInterval(3.0 * 3600),
                endDate: wakeDayStart.addingTimeInterval(3.0 * 3600),
                stage: .asleepCore
            ),
        ]
        #expect(
            HealthKitSleepQuery.computeSleepRecord(
                from: nonAsleepOnly,
                wakeDayStart: wakeDayStart,
                calendar: calendar
            ) == nil
        )
    }

    @Test("AC-1: HealthKitNutritionQuery attributes partial Fitatu macros and isolates mixed sources")
    func nutritionQueryPartialAndMixedSources() throws {
        let fitatuMacrosOnly = [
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
        let partialFitatu = try #require(
            HealthKitNutritionQuery.selectPreferredNutrition(from: fitatuMacrosOnly)
        )
        #expect(partialFitatu.source == .fitatuViaHealthKit)
        #expect(partialFitatu.caloriesKcal == 0)
        #expect(partialFitatu.proteinGrams == 145)
        #expect(partialFitatu.carbsGrams == 210)
        #expect(partialFitatu.reportedFields == [.protein, .carbohydrates])
        #expect(!partialFitatu.isComplete)

        let mixedSamples = makeMixedNutritionSamples()
        let grouped = HealthKitNutritionQuery.aggregateBySource(from: mixedSamples)
        #expect(grouped.count == 2)
        let fitatuTotal = try #require(grouped.first { $0.source == .fitatuViaHealthKit })
        #expect(fitatuTotal.caloriesKcal == 1900)
        #expect(fitatuTotal.proteinGrams == 155)
        #expect(fitatuTotal.fatGrams == 0)

        let appleTotal = try #require(grouped.first { $0.source == .appleHealth })
        #expect(appleTotal.caloriesKcal == 600)
        #expect(appleTotal.fatGrams == 40)
        #expect(HealthKitNutritionQuery.selectPreferredNutrition(from: mixedSamples) == fitatuTotal)
        #expect(HealthKitNutritionQuery.selectPreferredNutrition(from: []) == nil)
    }

    @Test("AC-1: HealthKitNutritionQuery attributes non-Fitatu partial samples to appleHealth")
    func nutritionQueryNonFitatuSource() throws {
        let appleOnly = [
            NutritionSampleRecord(
                kind: .caloriesKcal,
                value: 1750,
                sourceBundleIdentifier: "com.myfitnesspal.mfp",
                sourceName: "MyFitnessPal"
            ),
        ]
        let nonFitatu = try #require(HealthKitNutritionQuery.selectPreferredNutrition(from: appleOnly))
        #expect(nonFitatu.source == .appleHealth)
        #expect(nonFitatu.caloriesKcal == 1750)
    }

    #if canImport(HealthKit)
        @Test("AC-1: AppleHealthKitDataSource handles unavailable device and empty days safely")
        func appleHealthKitUnavailableAndEmptyDays() async throws {
            let laCalendar = try makeCalendar(identifier: "America/Los_Angeles")
            let instant = Date(timeIntervalSince1970: 1_760_068_800)

            let unavailableSource = AppleHealthKitDataSource(
                backend: StubHealthKitBackend(isHealthDataAvailable: false),
                calendar: laCalendar
            )
            #expect(await unavailableSource.authorizationStatus() == .notAvailable)
            #expect(try await unavailableSource.requestAuthorization() == .notAvailable)
            #expect(try await unavailableSource.fetchSnapshots(from: instant, to: instant).isEmpty)

            let emptySource = AppleHealthKitDataSource(
                backend: StubHealthKitBackend(isHealthDataAvailable: true, authRequestStatus: .unnecessary),
                calendar: laCalendar
            )
            #expect(try await emptySource.fetchSnapshots(from: instant, to: instant).isEmpty)
        }

        @Test(
            "AC-1: AppleHealthKitDataSource models read prompt completion, partial metrics, and local day ID"
        )
        func appleHealthKitPromptPartialMetricsAndTimezone() async throws {
            let laCalendar = try makeCalendar(identifier: "America/Los_Angeles")
            let instant = Date(timeIntervalSince1970: 1_760_068_800) // 2025-10-09 local in LA
            let dayStart = laCalendar.startOfDay(for: instant)
            let backend = makePartialBackend(dayStart: dayStart)

            let source = AppleHealthKitDataSource(backend: backend, calendar: laCalendar)
            #expect(await source.authorizationStatus() == .notDetermined)
            #expect(try await source.requestAuthorization() == .requestCompleted)
            #expect(await source.authorizationStatus() == .requestCompleted)

            let fetched = try await source.fetchSnapshots(from: instant, to: instant)
            let snap = try #require(fetched.first)
            #expect(fetched.count == 1)
            #expect(snap.id == "2025-10-09")
            #expect(snap.measuredSteps == 0)
            #expect(snap.measuredActiveEnergyKcal == nil)
            #expect(snap.sleep?.durationHours == 7.5)
            #expect(snap.restingHeartRateBpm == 53.0)
            #expect(snap.hrvMilliseconds == nil)
            #expect(snap.nutrition?.source == .fitatuViaHealthKit)
            #expect(snap.nutrition?.proteinGrams == 140)
        }

        @Test("HealthKitHeartQuery preserves partial metrics and returns nil when both absent")
        func healthKitHeartQueryBoundaries() {
            #expect(HealthKitHeartQuery.makeMetrics(rhr: 55.0, hrv: nil)?.restingHeartRateBpm == 55.0)
            #expect(HealthKitHeartQuery.makeMetrics(rhr: 55.0, hrv: nil)?.hrvMilliseconds == nil)
            #expect(HealthKitHeartQuery.makeMetrics(rhr: nil, hrv: 65.0)?.hrvMilliseconds == 65.0)
            #expect(HealthKitHeartQuery.makeMetrics(rhr: nil, hrv: nil) == nil)
        }
    #endif
}

private extension HealthKitQueryTests {
    #if canImport(HealthKit)
        func makePartialBackend(dayStart: Date) -> StubHealthKitBackend {
            StubHealthKitBackend(
                isHealthDataAvailable: true,
                authRequestStatus: .shouldRequest,
                stepResults: [dayStart: .success(0.0)],
                energyResults: [dayStart: .failure(HealthSyncError.queryFailed("denied"))],
                sleepResults: [
                    dayStart: .success([
                        SleepSampleInterval(
                            startDate: dayStart.addingTimeInterval(-1.5 * 3600),
                            endDate: dayStart.addingTimeInterval(6.0 * 3600),
                            stage: .asleepCore
                        ),
                    ]),
                ],
                heartResults: [dayStart: HeartMetrics(restingHeartRateBpm: 53.0, hrvMilliseconds: nil)],
                nutritionResults: [
                    dayStart: [
                        NutritionSampleRecord(
                            kind: .proteinGrams,
                            value: 140,
                            sourceBundleIdentifier: "com.fitatu.tracker",
                            sourceName: "Fitatu"
                        ),
                    ],
                ]
            )
        }
    #endif

    func makeUTCWakeDay() throws -> (Calendar, Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let wakeDayStart = try #require(
            calendar.date(from: DateComponents(year: 2025, month: 10, day: 9, hour: 0, minute: 0))
        )
        return (calendar, wakeDayStart)
    }

    func makeCalendar(identifier: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: identifier))
        return calendar
    }

    func makeOvernightMixedSleepSamples(wakeDayStart: Date) -> [SleepSampleInterval] {
        [
            SleepSampleInterval(
                startDate: wakeDayStart.addingTimeInterval(-2.0 * 3600),
                endDate: wakeDayStart.addingTimeInterval(7.0 * 3600),
                stage: .inBed
            ),
            SleepSampleInterval(
                startDate: wakeDayStart.addingTimeInterval(1.0 * 3600),
                endDate: wakeDayStart.addingTimeInterval(2.0 * 3600),
                stage: .awake
            ),
            SleepSampleInterval(
                startDate: wakeDayStart.addingTimeInterval(-0.5 * 3600),
                endDate: wakeDayStart.addingTimeInterval(1.0 * 3600),
                stage: .asleepDeep
            ),
            SleepSampleInterval(
                startDate: wakeDayStart.addingTimeInterval(-1.5 * 3600),
                endDate: wakeDayStart.addingTimeInterval(1.0 * 3600),
                stage: .asleepCore
            ),
            SleepSampleInterval(
                startDate: wakeDayStart.addingTimeInterval(2.0 * 3600),
                endDate: wakeDayStart.addingTimeInterval(6.5 * 3600),
                stage: .asleepREM
            ),
            SleepSampleInterval(
                startDate: wakeDayStart.addingTimeInterval(2.0 * 3600),
                endDate: wakeDayStart.addingTimeInterval(5.0 * 3600),
                stage: .asleepUnspecified
            ),
            SleepSampleInterval(
                startDate: wakeDayStart.addingTimeInterval(22.0 * 3600),
                endDate: wakeDayStart.addingTimeInterval(23.5 * 3600),
                stage: .asleepCore
            ),
        ]
    }

    func makeMixedNutritionSamples() -> [NutritionSampleRecord] {
        [
            NutritionSampleRecord(
                kind: .caloriesKcal,
                value: 1900,
                sourceBundleIdentifier: "com.fitatu.tracker",
                sourceName: "Fitatu"
            ),
            NutritionSampleRecord(
                kind: .proteinGrams,
                value: 155,
                sourceBundleIdentifier: "com.fitatu.tracker",
                sourceName: "Fitatu"
            ),
            NutritionSampleRecord(
                kind: .caloriesKcal,
                value: 600,
                sourceBundleIdentifier: "com.apple.Health",
                sourceName: "Health"
            ),
            NutritionSampleRecord(
                kind: .fatGrams,
                value: 40,
                sourceBundleIdentifier: "com.apple.Health",
                sourceName: "Health"
            ),
        ]
    }
}

@Test("HealthKit sample pages query one extra row to detect whether more data is available")
func healthKitSamplePageLookahead() {
    #expect(HealthKitCoachPagination.queryLimit(for: 1) == 2)
    #expect(HealthKitCoachPagination.queryLimit(for: 100) == 101)
    #expect(!HealthKitCoachPagination.hasMore(sampleCount: 100, limit: 100))
    #expect(HealthKitCoachPagination.hasMore(sampleCount: 101, limit: 100))
}
