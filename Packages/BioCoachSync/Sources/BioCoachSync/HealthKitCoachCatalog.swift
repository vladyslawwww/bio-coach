#if canImport(HealthKit) && os(iOS)
    import HealthKit

    /// Public sample types that can be requested with standard read authorization.
    enum HealthKitCoachCatalog {
        static let samples: [HKSampleType] = quantities.map { HKQuantityType($0) }
            + categories.map { HKCategoryType($0) } + specialSamples + newerSamples

        static var objectSamples: [HKSampleType] {
            var types: [HKSampleType] = [HKObjectType.visionPrescriptionType()]
            if #available(iOS 26.0, *) {
                types.append(HKObjectType.medicationDoseEventType())
            }
            return types
        }

        static let characteristics = [
            HKCharacteristicType(.activityMoveMode), HKCharacteristicType(.biologicalSex),
            HKCharacteristicType(.bloodType), HKCharacteristicType(.dateOfBirth),
            HKCharacteristicType(.fitzpatrickSkinType), HKCharacteristicType(.wheelchairUse),
        ]

        private static let specialSamples: [HKSampleType] = [
            HKObjectType.workoutType(), HKObjectType.audiogramSampleType(),
            HKObjectType.electrocardiogramType(), HKObjectType.stateOfMindType(),
            HKSeriesType.heartbeat(), HKSeriesType.workoutRoute(),
            HKScoredAssessmentType(.init(rawValue: "HKScoredAssessmentTypeIdentifierGAD7")),
            HKScoredAssessmentType(.init(rawValue: "HKScoredAssessmentTypeIdentifierPHQ9")),
        ]

        private static var newerSamples: [HKSampleType] {
            var samples: [HKSampleType] = []
            if #available(iOS 26.2, *) {
                appendCategory("HKCategoryTypeIdentifierHypertensionEvent", to: &samples)
            }
            if #available(iOS 27.0, *) {
                appendQuantity("HKQuantityTypeIdentifierHeartRateVariabilityRMSSD", to: &samples)
                appendCategory("HKCategoryTypeIdentifierBleedingAfterMenopause", to: &samples)
                appendCategory("HKCategoryTypeIdentifierMenopausalState", to: &samples)
            }
            if #available(iOS 27.3, *) {
                appendQuantity("HKQuantityTypeIdentifierHipCircumference", to: &samples)
            }
            return samples
        }

        private static func appendCategory(_ rawValue: String, to list: inout [HKSampleType]) {
            let id = HKCategoryTypeIdentifier(rawValue: rawValue)
            if let type = HKObjectType.categoryType(forIdentifier: id) {
                list.append(type)
            }
        }

        private static func appendQuantity(_ rawValue: String, to list: inout [HKSampleType]) {
            let id = HKQuantityTypeIdentifier(rawValue: rawValue)
            if let type = HKObjectType.quantityType(forIdentifier: id) {
                list.append(type)
            }
        }
    }
#endif
