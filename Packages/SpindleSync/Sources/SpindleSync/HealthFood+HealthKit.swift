#if canImport(HealthKit)
    import HealthKit
    import SpindleDomain

    extension HealthFood {
        struct Quantity {
            let type: HKQuantityType
            let unit: HKUnit
            let amount: (FoodFacts) -> Double?
        }

        static var quantities: [Quantity] {
            [
                Quantity(type: .init(.dietaryEnergyConsumed), unit: .kilocalorie()) { $0.energyKcal },
                Quantity(type: .init(.dietaryProtein), unit: .gram()) { $0.proteinGrams },
                Quantity(type: .init(.dietaryCarbohydrates), unit: .gram()) { $0.carbsGrams },
                Quantity(type: .init(.dietaryFatTotal), unit: .gram()) { $0.fatGrams },
                // Salt is 2.5 times its sodium on EU labels.
                Quantity(type: .init(.dietarySodium), unit: .gram()) { $0.nutrients[.salt].map { $0 / 2.5 } },
            ] + Nutrient.allCases.compactMap { nutrient in
                nutrient.healthType.map { type in
                    Quantity(type: HKQuantityType(type), unit: nutrient.healthUnit) { $0.nutrients[nutrient] }
                }
            }
        }
    }

    private extension Nutrient {
        var healthUnit: HKUnit {
            switch unit {
            case .grams: .gram()
            case .milligrams: .gramUnit(with: .milli)
            case .micrograms: .gramUnit(with: .micro)
            }
        }

        /// `nil` where Apple Health has no such type. Caffeine is written from its own log instead, so that
        /// a coffee logged in both places counts once.
        var healthType: HKQuantityTypeIdentifier? {
            mainHealthType ?? vitaminHealthType ?? mineralHealthType
        }

        private var mainHealthType: HKQuantityTypeIdentifier? {
            switch self {
            case .sugars: .dietarySugar
            case .saturates: .dietaryFatSaturated
            case .monounsaturates: .dietaryFatMonounsaturated
            case .polyunsaturates: .dietaryFatPolyunsaturated
            case .fiber: .dietaryFiber
            case .cholesterol: .dietaryCholesterol
            default: nil
            }
        }

        private var vitaminHealthType: HKQuantityTypeIdentifier? {
            switch self {
            case .vitaminA: .dietaryVitaminA
            case .vitaminB1: .dietaryThiamin
            case .vitaminB2: .dietaryRiboflavin
            case .vitaminB3: .dietaryNiacin
            case .vitaminB5: .dietaryPantothenicAcid
            case .vitaminB6: .dietaryVitaminB6
            case .biotin: .dietaryBiotin
            case .folate: .dietaryFolate
            case .vitaminB12: .dietaryVitaminB12
            case .vitaminC: .dietaryVitaminC
            case .vitaminD: .dietaryVitaminD
            case .vitaminE: .dietaryVitaminE
            case .vitaminK: .dietaryVitaminK
            default: nil
            }
        }

        private var mineralHealthType: HKQuantityTypeIdentifier? {
            switch self {
            case .calcium: .dietaryCalcium
            case .copper: .dietaryCopper
            case .iodine: .dietaryIodine
            case .iron: .dietaryIron
            case .magnesium: .dietaryMagnesium
            case .phosphorus: .dietaryPhosphorus
            case .potassium: .dietaryPotassium
            case .selenium: .dietarySelenium
            case .zinc: .dietaryZinc
            default: nil
            }
        }
    }

    private extension HKSampleType {
        /// "DietaryProtein", short because the ledger repeats it for every food that misses it.
        var partName: String {
            identifier.replacing("HKQuantityTypeIdentifier", with: "")
        }
    }

    public extension AppleHealthKitDataSource {
        /// Names one food in Apple Health. The system's own sync identifier would allow only one copy, and an
        /// old one can have to stay until the user allows its nutrients again.
        private static let foodKey = "SpindleFood"

        func allowedNutrients() -> Set<String> {
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else { return [] }
            return Set(HealthFood.quantities.map(\.type)
                .filter { store.authorizationStatus(for: $0) == .sharingAuthorized }
                .map(\.partName))
        }

        /// Writes one food with the nutrients the user allows. An edited food replaces its older copy.
        /// Returns
        /// the nutrients that the user has to allow first.
        internal func writeFood(
            _ food: HealthFood,
            record: HealthWriteRecord,
            store: HKHealthStore
        ) async throws -> Set<String> {
            var samples: Set<HKSample> = []
            var missing: Set<String> = []
            for quantity in HealthFood.quantities {
                guard let amount = quantity.amount(food.facts) else { continue }
                guard store.authorizationStatus(for: quantity.type) == .sharingAuthorized else {
                    missing.insert(quantity.type.partName)
                    continue
                }
                samples.insert(HKQuantitySample(
                    type: quantity.type,
                    quantity: HKQuantity(unit: quantity.unit, doubleValue: amount),
                    start: record.start,
                    end: record.end
                ))
            }
            guard !samples.isEmpty else { throw HealthSyncError.authorizationDenied }
            // Removing first means a crash here leaves a gap that the next run fills, never a duplicate.
            try await missing.formUnion(deleteFood(record, store: store))
            try await store.save(HKCorrelation(
                type: HKCorrelationType(.food),
                start: record.start,
                end: record.end,
                objects: samples,
                metadata: [
                    Self.foodKey: record.syncID,
                    HKMetadataKeyFoodType: food.name,
                    HKMetadataKeyWasUserEntered: true,
                ]
            ))
            return missing
        }

        /// Returns the nutrients that must stay because the user no longer allows them. Their food stays too:
        /// without it nothing would lead back to them.
        internal func deleteFood(
            _ record: HealthWriteRecord,
            store: HKHealthStore
        ) async throws -> Set<String> {
            var deletable: [HKSample] = []
            var kept: Set<String> = []
            let copies = try await ownedSamples(
                type: HKCorrelationType(.food), key: Self.foodKey, syncID: record.syncID, store: store
            )
            for copy in copies.compactMap({ $0 as? HKCorrelation }) {
                let denied = copy.objects.filter {
                    store.authorizationStatus(for: $0.sampleType) != .sharingAuthorized
                }
                deletable += copy.objects.subtracting(denied)
                if denied.isEmpty {
                    deletable.append(copy)
                }
                kept.formUnion(denied.map(\.sampleType.partName))
            }
            if !deletable.isEmpty {
                try await store.delete(deletable)
            }
            return kept
        }
    }
#endif
