#if canImport(HealthKit) && os(iOS)
    public import Foundation
    import HealthKit

    public extension AppleHealthKitDataSource {
        static var coachSeriesIdentifiers: [String] {
            [HKSeriesType.heartbeat(), HKSeriesType.workoutRoute(), HKObjectType.electrocardiogramType()]
                .map(\.identifier)
        }

        func fetchCoachSeries(
            type identifier: String,
            id: UUID,
            offset: Int
        ) async throws -> (points: [[String: Double]], nextOffset: Int?) {
            guard
                Self.coachSeriesIdentifiers.contains(identifier),
                let type = HealthKitCoachCatalog.samples.first(where: { $0.identifier == identifier }),
                let store = (backend as? LiveHealthKitBackend)?.healthStore,
                offset >= 0
            else { throw HealthSyncError.queryFailed("Invalid Apple Health series request.") }
            let sample = try await Self.coachSeriesSample(store: store, type: type, id: id)
            return switch sample {
            case let route as HKWorkoutRoute:
                try await Self.seriesPage(
                    HKWorkoutRouteQueryDescriptor(route).results(for: store),
                    offset: offset
                ) {
                    [
                        "latitude": $0.coordinate.latitude,
                        "longitude": $0.coordinate.longitude,
                        "altitude_m": $0.altitude,
                        "timestamp_unix": $0.timestamp.timeIntervalSince1970,
                    ]
                }
            case let beats as HKHeartbeatSeriesSample:
                try await Self.seriesPage(
                    HKHeartbeatSeriesQueryDescriptor(beats).results(for: store),
                    offset: offset
                ) {
                    ["seconds": $0.timeIntervalSinceStart, "preceded_by_gap": $0.precededByGap ? 1 : 0]
                }
            case let ecg as HKElectrocardiogram:
                try await Self.seriesPage(
                    HKElectrocardiogramQueryDescriptor(ecg).results(for: store),
                    offset: offset
                ) {
                    [
                        "seconds": $0.timeSinceSampleStart,
                        "lead_i_microvolts": $0.quantity(for: .appleWatchSimilarToLeadI)?
                            .doubleValue(for: .voltUnit(with: .micro)),
                    ].compactMapValues { $0 }
                }
            default: throw HealthSyncError.queryFailed("Unsupported Apple Health series.")
            }
        }

        private static func coachSeriesSample(store: HKHealthStore, type: HKSampleType, id: UUID) async throws
            -> HKSample
        {
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.sample(type: type, predicate: HKQuery.predicateForObject(with: id))],
                sortDescriptors: [],
                limit: 1
            )
            guard let sample = try await descriptor.result(for: store).first else {
                throw HealthSyncError.queryFailed("No readable Apple Health series with that identifier.")
            }
            return sample
        }

        private static func seriesPage<Points: AsyncSequence>(
            _ points: Points,
            offset: Int,
            transform: (Points.Element) -> [String: Double]
        ) async throws -> (points: [[String: Double]], nextOffset: Int?) {
            var page: [[String: Double]] = []
            var index = 0
            for try await point in points {
                try Task.checkCancellation()
                if index >= offset {
                    guard page.count < 150 else { return (page, index) }
                    page.append(transform(point).filter(\.value.isFinite))
                }
                index += 1
            }
            return (page, nil)
        }
    }
#endif
