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
            switch sample {
            case let sample as HKQuantitySample:
                if let unit, sample.quantity.is(compatibleWith: unit) {
                    self.unit = unit.unitString
                    values["value"] = sample.quantity.doubleValue(for: unit)
                }
            case let sample as HKCategorySample:
                values["category"] = Double(sample.value)
            case let sample as HKWorkout:
                values["activity_type"] = Double(sample.workoutActivityType.rawValue)
                values["duration_seconds"] = sample.duration
            default:
                setSpecializedValues(for: sample)
            }
            values = values.filter(\.value.isFinite)
        }

        private mutating func setSpecializedValues(for sample: HKSample) {
            switch sample {
            case let sample as HKStateOfMind:
                values["valence"] = sample.valence
                values["kind"] = Double(sample.kind.rawValue)
                classifications = [
                    "labels": sample.labels.map(\.rawValue),
                    "associations": sample.associations.map(\.rawValue),
                ]
            case let sample as HKElectrocardiogram:
                values["classification"] = Double(sample.classification.rawValue)
                values["average_heart_rate_bpm"] = sample.averageHeartRate?.doubleValue(
                    for: HKUnit.count().unitDivided(by: .minute())
                )
                values["voltage_measurement_count"] = Double(sample.numberOfVoltageMeasurements)
            case let sample as HKAudiogramSample:
                if #available(iOS 18.1, *) {
                    points = sample.sensitivityPoints.flatMap { point in
                        point.tests.map { test in
                            [
                                "frequency_hz": point.frequency.doubleValue(for: .hertz()),
                                "sensitivity_dbhl": test.sensitivity.doubleValue(for: .decibelHearingLevel()),
                                "side": Double(test.side.rawValue),
                                "conduction_type": Double(test.type.rawValue),
                            ]
                        }
                    }
                }
            case let sample as HKVisionPrescription:
                attributes = [
                    "issued_at": sample.dateIssued.ISO8601Format(),
                    "expires_at": sample.expirationDate?.ISO8601Format(),
                ].compactMapValues { $0 }
                values = Self.visionValues(sample)
            case let sample as HKClinicalRecord:
                attributes = ["display_name": sample.displayName]
                attributes?["resource_type"] = sample.fhirResource?.resourceType.rawValue
            case let sample as HKScoredAssessment:
                values["score"] = Double(sample.score)
            case let sample as HKSeriesSample:
                values["point_count"] = Double(sample.count)
            default:
                break
            }
        }

        private static func visionValues(_ prescription: HKVisionPrescription) -> [String: Double] {
            let lenses: [String: HKLensSpecification?]
            if let glasses = prescription as? HKGlassesPrescription {
                lenses = ["right": glasses.rightEye, "left": glasses.leftEye]
            } else if let contacts = prescription as? HKContactsPrescription {
                lenses = ["right": contacts.rightEye, "left": contacts.leftEye]
            } else {
                return [:]
            }
            var values: [String: Double] = [:]
            for (side, lens) in lenses.compactMapValues({ $0 }) {
                values["\(side)_sphere_D"] = lens.sphere.doubleValue(for: .diopter())
                values["\(side)_cylinder_D"] = lens.cylinder?.doubleValue(for: .diopter())
                values["\(side)_axis_degrees"] = lens.axis?.doubleValue(for: .degreeAngle())
                values["\(side)_add_power_D"] = lens.addPower?.doubleValue(for: .diopter())
            }
            return values
        }
    }

    public extension AppleHealthKitDataSource {
        /// Identifiers are discoverable without reading or disclosing any personal records.
        static var coachSampleIdentifiers: [String] {
            let samples = HealthKitCoachCatalog.samples + HealthKitCoachCatalog
                .objectSamples + HealthKitCoachCatalog.clinicalRecords
            let special = [coachActivitySummaryIdentifier] + [coachMedicationIdentifier].compactMap(\.self)
            return (samples.map(\.identifier) + coachCharacteristicIdentifiers + special).sorted()
        }

        static var coachMedicationIdentifier: String? {
            if #available(iOS 26.0, *) {
                return HKObjectType.userAnnotatedMedicationType().identifier
            }
            return nil
        }

        static var coachCharacteristicIdentifiers: [String] {
            HealthKitCoachCatalog.characteristics.map(\.identifier)
        }

        func requestCoachHealthAuthorization() async throws {
            let samples = Set<HKObjectType>(HealthKitCoachCatalog.samples)
            try await backend
                .requestAuthorization(readTypes: samples.union(HealthKitCoachCatalog.characteristics))
        }

        func fetchCoachCharacteristic(type identifier: String) throws -> [String: Int] {
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else {
                throw HealthSyncError.healthDataUnavailable
            }
            switch HKCharacteristicTypeIdentifier(rawValue: identifier) {
            case .activityMoveMode: return try ["mode": store.activityMoveMode().activityMoveMode.rawValue]
            case .biologicalSex: return try ["sex": store.biologicalSex().biologicalSex.rawValue]
            case .bloodType: return try ["blood_type": store.bloodType().bloodType.rawValue]
            case .dateOfBirth:
                let date = try store.dateOfBirthComponents()
                return ["year": date.year, "month": date.month, "day": date.day].compactMapValues { $0 }
            case .fitzpatrickSkinType: return try ["skin_type": store.fitzpatrickSkinType().skinType.rawValue]
            case .wheelchairUse: return try ["wheelchair_use": store.wheelchairUse().wheelchairUse.rawValue]
            default: throw HealthSyncError.queryFailed("Unknown Apple Health characteristic.")
            }
        }

        func fetchCoachSamples(
            type identifier: String,
            from start: Date,
            to end: Date,
            limit: Int
        ) async throws -> (samples: [HealthKitCoachSample], hasMore: Bool) {
            let types = HealthKitCoachCatalog.samples + HealthKitCoachCatalog
                .objectSamples + HealthKitCoachCatalog.clinicalRecords
            guard
                let type = types.first(where: { $0.identifier == identifier }),
                start < end,
                (1 ... 100).contains(limit)
            else { throw HealthSyncError.queryFailed("Invalid Apple Health sample request.") }
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else {
                throw HealthSyncError.healthDataUnavailable
            }
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            if let prescription = type as? HKPrescriptionType {
                try await store.requestPerObjectReadAuthorization(for: prescription, predicate: predicate)
            }
            if #available(iOS 26.0, *), type is HKMedicationDoseEventType {
                return try await Self.fetchCoachDoses(
                    store: store,
                    type: type,
                    predicate: predicate,
                    limit: limit
                )
            }
            let descriptor = HKSampleQueryDescriptor(
                predicates: [HKSamplePredicate.sample(type: type, predicate: predicate)],
                sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
                limit: limit + 1
            )
            let samples = try await descriptor.result(for: store)
            guard !samples.isEmpty else { return ([], false) }
            let unit: HKUnit?
            if let quantityType = type as? HKQuantityType {
                unit = try await store.preferredUnits(for: [quantityType])[quantityType]
                guard unit != nil else {
                    throw HealthSyncError.queryFailed("Apple Health did not provide a unit for this type.")
                }
            } else {
                unit = nil
            }
            return (
                samples.prefix(limit).map { HealthKitCoachSample(sample: $0, unit: unit) },
                samples.count > limit
            )
        }
    }
#endif
