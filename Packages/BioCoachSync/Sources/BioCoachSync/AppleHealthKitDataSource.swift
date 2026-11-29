#if canImport(HealthKit)
    public import BioCoachDomain
    public import Foundation
    public import HealthKit
    import OSLog

    /// Production Apple HealthKit data source querying steps, energy, sleep, heart metrics, and Fitatu
    /// nutrition.
    public actor AppleHealthKitDataSource: HealthDataSourceProtocol {
        public let sourceKind: DataSourceKind = .appleHealth
        private let healthStore: HKHealthStore?
        private let logger = Logger(subsystem: "dev.biocoach", category: "HealthKitSync")

        public init(healthStore: HKHealthStore? = nil) {
            if let healthStore {
                self.healthStore = healthStore
            } else if HKHealthStore.isHealthDataAvailable() {
                self.healthStore = HKHealthStore()
            } else {
                self.healthStore = nil
            }
        }

        public func authorizationStatus() async -> HealthAuthorizationStatus {
            guard let healthStore, HKHealthStore.isHealthDataAvailable() else {
                return .notAvailable
            }
            let stepType = HKQuantityType(.stepCount)
            switch healthStore.authorizationStatus(for: stepType) {
            case .notDetermined:
                return .notDetermined
            case .sharingAuthorized:
                return .sharingAuthorized
            case .sharingDenied:
                return .sharingDenied
            @unknown default:
                return .notDetermined
            }
        }

        public func requestAuthorization() async throws -> HealthAuthorizationStatus {
            guard let healthStore, HKHealthStore.isHealthDataAvailable() else {
                return .notAvailable
            }

            let readTypes: Set<HKObjectType> = [
                HKObjectType.workoutType(),
                HKQuantityType(.stepCount),
                HKQuantityType(.activeEnergyBurned),
                HKCategoryType(.sleepAnalysis),
                HKQuantityType(.restingHeartRate),
                HKQuantityType(.heartRateVariabilitySDNN),
                HKQuantityType(.dietaryEnergyConsumed),
                HKQuantityType(.dietaryProtein),
                HKQuantityType(.dietaryCarbohydrates),
                HKQuantityType(.dietaryFatTotal),
            ]

            try await healthStore.requestAuthorization(toShare: [], read: readTypes)
            // HealthKit intentionally withholds read authorization details.
            return .sharingAuthorized
        }

        public func fetchSnapshots(
            from startDate: Date,
            to endDate: Date
        ) async throws -> [DailyHealthSnapshot] {
            guard let healthStore, HKHealthStore.isHealthDataAvailable() else {
                return []
            }

            let calendar = Calendar.current
            var currentDayStart = calendar.startOfDay(for: startDate)
            let dayEnd = calendar.startOfDay(for: endDate)
            var snapshots: [DailyHealthSnapshot] = []

            let formatter = ISO8601DateFormatter()
            formatter.timeZone = calendar.timeZone
            formatter.formatOptions = [.withFullDate]

            while currentDayStart <= dayEnd {
                guard let nextDayStart = calendar.date(byAdding: .day, value: 1, to: currentDayStart) else {
                    break
                }
                let dayId = formatter.string(from: currentDayStart)
                let snapshot = await queryDay(
                    dayId: dayId,
                    dayStart: currentDayStart,
                    dayEnd: nextDayStart,
                    healthStore: healthStore
                )
                snapshots.append(snapshot)
                currentDayStart = nextDayStart
            }

            return snapshots
        }

        private func queryDay(
            dayId: String,
            dayStart: Date,
            dayEnd: Date,
            healthStore: HKHealthStore
        ) async -> DailyHealthSnapshot {
            let steps = await safeQuerySum(
                type: HKQuantityType(.stepCount),
                unit: .count(),
                start: dayStart,
                end: dayEnd
            )
            let energy = await safeQuerySum(
                type: HKQuantityType(.activeEnergyBurned),
                unit: .kilocalorie(),
                start: dayStart,
                end: dayEnd
            )
            let sleep = await HealthKitSleepQuery.querySleep(
                start: dayStart,
                end: dayEnd,
                healthStore: healthStore
            )
            let heart = await HealthKitHeartQuery.queryHeart(
                start: dayStart,
                end: dayEnd,
                healthStore: healthStore
            )
            let nutrition = await HealthKitNutritionQuery.queryNutrition(
                start: dayStart,
                end: dayEnd,
                healthStore: healthStore,
                querySum: { [weak self] type, unit, start, end in
                    await self?.safeQuerySum(type: type, unit: unit, start: start, end: end) ?? 0.0
                }
            )

            let strength = await strengthSessions(start: dayStart, end: dayEnd, store: healthStore)
            return DailyHealthSnapshot(
                id: dayId,
                day: dayStart,
                steps: Int(steps),
                activeEnergyKcal: Int(energy),
                sleep: sleep,
                nutrition: nutrition,
                mood: nil,
                workouts: strength,
                heart: heart
            )
        }

        private func strengthSessions(
            start: Date,
            end: Date,
            store: HKHealthStore
        ) async -> [WorkoutSession] {
            do {
                return try await HealthKitWorkoutQuery.strengthSessions(start: start, end: end, store: store)
            } catch {
                logger.debug("Apple Health strength workouts could not be read.")
                return []
            }
        }

        private func safeQuerySum(
            type: HKQuantityType,
            unit: HKUnit,
            start: Date,
            end: Date
        ) async -> Double {
            guard let healthStore else { return 0.0 }
            do {
                return try await HealthKitSumQuery.querySum(
                    quantityType: type,
                    unit: unit,
                    start: start,
                    end: end,
                    healthStore: healthStore
                )
            } catch {
                logger.debug("Failed querying sum for quantity type: \(error.localizedDescription)")
                return 0.0
            }
        }
    }
#endif
