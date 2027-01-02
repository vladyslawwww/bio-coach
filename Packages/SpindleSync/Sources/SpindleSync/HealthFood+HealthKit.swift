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
        /// "DietaryProtein", short because the ledger repeats it for every food it is blocked in.
        var nutrientName: String {
            identifier.replacing("HKQuantityTypeIdentifier", with: "")
        }
    }

    public extension AppleHealthKitDataSource {
        /// Marks a food and each of its nutrients. Apple Health drops the food once one nutrient is deleted.
        /// Then only the mark leads to the rest.
        private static let foodKey = "SpindleFood"

        func allowedNutrients() -> Set<String> {
            guard let store = (backend as? LiveHealthKitBackend)?.healthStore else { return [] }
            return Set(store.allowedNutrientTypes.map(\.nutrientName))
        }

        nonisolated func nutrients(in record: HealthWriteRecord) -> Set<String> {
            guard let facts = record.food?.facts else { return [] }
            return Set(HealthFood.quantities.filter { $0.amount(facts) != nil }.map(\.type.nutrientName))
        }

        /// Writes one food with the nutrients the user allows. An edited food replaces its older copy.
        internal func writeFood(
            _ food: HealthFood,
            record: HealthWriteRecord,
            planned: Set<String>,
            store: HKHealthStore
        ) async throws -> Set<String> {
            // Removing first means a crash here leaves a gap that the next run fills, never a duplicate.
            let settled = try await deleteFood(record, store: store).intersection(planned)
            let writable = store.allowedNutrientTypes.filter { settled.contains($0.nutrientName) }
            let samples = Set(HealthFood.quantities.compactMap { quantity -> HKSample? in
                guard writable.contains(quantity.type), let amount = quantity.amount(food.facts) else {
                    return nil
                }
                return HKQuantitySample(
                    type: quantity.type,
                    quantity: HKQuantity(unit: quantity.unit, doubleValue: amount),
                    start: record.start,
                    end: record.end,
                    metadata: [Self.foodKey: record.syncID]
                )
            })
            guard !samples.isEmpty else {
                return settled.intersection(writable.map(\.nutrientName))
            }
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
            let written = Set(writable.intersection(store.allowedNutrientTypes).map(\.nutrientName))
            return settled.intersection(written)
        }

        internal func deleteFood(
            _ record: HealthWriteRecord, store: HKHealthStore
        ) async throws -> Set<String> {
            let allowed = store.allowedNutrientTypes
            guard !allowed.isEmpty else { throw HealthSyncError.authorizationDenied }
            let copies = try await ownedSamples(
                types: [HKCorrelationType(.food)] + allowed,
                key: Self.foodKey,
                syncID: record.syncID,
                store: store
            )
            if !copies.isEmpty {
                try await store.delete(copies)
            }
            // A nutrient the user stopped allowing just now was left out of the search without an error.
            return Set(allowed.intersection(store.allowedNutrientTypes).map(\.nutrientName))
        }
    }

    private extension HKHealthStore {
        var allowedNutrientTypes: Set<HKQuantityType> {
            Set(HealthFood.quantities.map(\.type)
                .filter { authorizationStatus(for: $0) == .sharingAuthorized })
        }
    }
#endif
