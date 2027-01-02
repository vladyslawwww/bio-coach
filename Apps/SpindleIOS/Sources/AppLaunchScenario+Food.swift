#if DEBUG
    import Foundation
    import SpindleDomain
    import SpindlePersistence
    import SpindleSync

    extension AppLaunchScenario {
        /// `nil` stands for storage that could not be opened.
        var foodRepository: FoodRepository? {
            guard self != .foodError else { return nil }
            do {
                let entries = self == .foodPopulated ? try Self.eaten() : []
                return try FoodRepository.inMemory(
                    foods: entries.map(\.food), entries: entries.map(\.entry)
                )
            } catch {
                return nil
            }
        }

        /// Stands in for Open Food Facts, so launch scenarios never use the network.
        var productLookup: OpenFoodFactsClient {
            let isOffline = self == .foodOffline
            return OpenFoodFactsClient { request in
                if isOffline {
                    throw URLError(.notConnectedToInternet)
                }
                let url = request.url ?? URL.applicationSupportDirectory
                let isKnown = url.path.contains("5901234123457")
                let reply = HTTPURLResponse(
                    url: url, statusCode: isKnown ? 200 : 404, httpVersion: nil, headerFields: nil
                )
                return (Data(Self.product.utf8), reply ?? URLResponse())
            }
        }

        private static let product = """
        {"product": {"product_name": "Sample oat crackers", "brands": "Sample", "product_quantity": 180,
        "product_quantity_unit": "g", "serving_quantity": 30, "nutriments": {"energy-kcal_100g": 431,
        "proteins_100g": 11, "carbohydrates_100g": 62, "fat_100g": 14, "sugars_100g": 1.5,
        "saturated-fat_100g": 2, "fiber_100g": 9, "salt_100g": 1.1}}}
        """

        private struct Item {
            let food: Food
            let entry: FoodEntry
        }

        private static func eaten() throws -> [Item] {
            let skyr = try sample("Sample skyr", [63, 11, 4, 0.2], .openFoodFacts, pack: 450)
            let bread = try sample("Sample rye bread", [245, 6.5, 47, 1.4], .label, pack: 500)
            let pierogi = try sample("Pierogi at a restaurant", [190, 6, 28, 6], .estimate)
            return try [(skyr, 200, -1), (bread, 63, -1), (pierogi, 300, 0), (bread, 80, -24)].map {
                try Item(food: $0.0, entry: FoodEntry(
                    food: $0.0, amount: $0.1, loggedAt: fixtureDate.addingTimeInterval($0.2 * 3600)
                ))
            }
        }

        private static func sample(
            _ name: String,
            _ main: [Double],
            _ origin: FoodOrigin,
            pack: Double? = nil
        ) throws -> Food {
            try Food(
                name: name,
                facts: FoodFacts(
                    energyKcal: main[0],
                    proteinGrams: main[1],
                    carbsGrams: main[2],
                    fatGrams: main[3],
                    nutrients: origin == .estimate ? [:] : [.salt: 0.8, .sugars: 3, .saturates: 0.2]
                ),
                portions: pack.map { try [FoodPortion(name: "Pack", amount: $0)] } ?? [],
                origin: origin,
                estimateMargin: origin == .estimate ? 0.3 : nil
            )
        }
    }
#endif
