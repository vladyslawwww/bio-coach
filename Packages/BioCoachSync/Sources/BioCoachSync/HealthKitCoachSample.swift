#if canImport(HealthKit) && os(iOS)
    public import Foundation
    import HealthKit

    /// A bounded Apple Health result with source provenance and timestamps.
    public struct HealthKitCoachSample: Encodable, Sendable {
        public let id: UUID
        public let start: Date
        public let end: Date
        public let source: String
        var unit: String?
        var values: [String: Double]
        var classifications: [String: [Int]]?
        var points: [[String: Double]]?
        var attributes: [String: String]?

        init(sample: HKSample, unit: HKUnit?) {
            id = sample.uuid
            start = sample.startDate
            end = sample.endDate
            source = sample.sourceRevision.source.bundleIdentifier
            values = [:]
            if let quantity = sample as? HKQuantitySample {
                setQuantityValues(quantity, unit: unit)
            } else if let category = sample as? HKCategorySample {
                values["category"] = Double(category.value)
            } else if let workout = sample as? HKWorkout {
                values["activity_type"] = Double(workout.workoutActivityType.rawValue)
                values["duration_seconds"] = workout.duration
            } else {
                setSpecializedValues(for: sample)
            }
            values = values.filter(\.value.isFinite)
        }

        private mutating func setQuantityValues(_ sample: HKQuantitySample, unit: HKUnit?) {
            guard let unit, sample.quantity.is(compatibleWith: unit) else { return }
            self.unit = unit.unitString
            values["value"] = sample.quantity.doubleValue(for: unit)
        }
    }
#endif
