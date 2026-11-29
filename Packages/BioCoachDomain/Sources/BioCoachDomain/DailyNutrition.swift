/// Daily nutrition totals typically synchronized from Fitatu via Apple HealthKit.
public struct DailyNutrition: Codable, Equatable, Sendable {
    public let caloriesKcal: Int
    public let proteinGrams: Double
    public let carbsGrams: Double
    public let fatGrams: Double
    public let targetCaloriesKcal: Int
    public let targetProteinGrams: Double
    public let source: DataSourceKind
    public let caloriesSource: DataSourceKind?
    public let proteinSource: DataSourceKind?
    public let carbsSource: DataSourceKind?
    public let fatSource: DataSourceKind?

    private enum CodingKeys: String, CodingKey {
        case caloriesKcal
        case proteinGrams
        case carbsGrams
        case fatGrams
        case targetCaloriesKcal
        case targetProteinGrams
        case source
        case caloriesSource
        case proteinSource
        case carbsSource
        case fatSource
    }

    public init(
        caloriesKcal: Int,
        proteinGrams: Double,
        carbsGrams: Double,
        fatGrams: Double,
        targetCaloriesKcal: Int,
        targetProteinGrams: Double,
        source: DataSourceKind = .fitatuViaHealthKit
    ) {
        self.caloriesKcal = max(0, caloriesKcal)
        self.proteinGrams = max(0, proteinGrams)
        self.carbsGrams = max(0, carbsGrams)
        self.fatGrams = max(0, fatGrams)
        self.targetCaloriesKcal = max(1, targetCaloriesKcal)
        self.targetProteinGrams = max(1, targetProteinGrams)
        self.source = source
        caloriesSource = source
        proteinSource = source
        carbsSource = source
        fatSource = source
    }

    public init(
        measuredCaloriesKcal: Int?,
        measuredProteinGrams: Double?,
        measuredCarbsGrams: Double?,
        measuredFatGrams: Double?,
        targetCaloriesKcal: Int,
        targetProteinGrams: Double,
        source: DataSourceKind = .fitatuViaHealthKit,
        caloriesSource: DataSourceKind? = nil,
        proteinSource: DataSourceKind? = nil,
        carbsSource: DataSourceKind? = nil,
        fatSource: DataSourceKind? = nil
    ) {
        caloriesKcal = measuredCaloriesKcal.map { max(0, $0) } ?? 0
        proteinGrams = measuredProteinGrams.map { max(0, $0) } ?? 0
        carbsGrams = measuredCarbsGrams.map { max(0, $0) } ?? 0
        fatGrams = measuredFatGrams.map { max(0, $0) } ?? 0
        self.targetCaloriesKcal = max(1, targetCaloriesKcal)
        self.targetProteinGrams = max(1, targetProteinGrams)
        self.source = source
        self.caloriesSource = measuredCaloriesKcal != nil ? (caloriesSource ?? source) : nil
        self.proteinSource = measuredProteinGrams != nil ? (proteinSource ?? source) : nil
        self.carbsSource = measuredCarbsGrams != nil ? (carbsSource ?? source) : nil
        self.fatSource = measuredFatGrams != nil ? (fatSource ?? source) : nil
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        caloriesKcal = try max(0, container.decode(Int.self, forKey: .caloriesKcal))
        proteinGrams = try max(0, container.decode(Double.self, forKey: .proteinGrams))
        carbsGrams = try max(0, container.decode(Double.self, forKey: .carbsGrams))
        fatGrams = try max(0, container.decode(Double.self, forKey: .fatGrams))
        targetCaloriesKcal = try max(1, container.decode(Int.self, forKey: .targetCaloriesKcal))
        targetProteinGrams = try max(1, container.decode(Double.self, forKey: .targetProteinGrams))
        let decodedSource = try container.decode(DataSourceKind.self, forKey: .source)
        source = decodedSource
        caloriesSource = try Self.decodeSource(
            forKey: .caloriesSource,
            fallback: decodedSource,
            in: container
        )
        proteinSource = try Self.decodeSource(forKey: .proteinSource, fallback: decodedSource, in: container)
        carbsSource = try Self.decodeSource(forKey: .carbsSource, fallback: decodedSource, in: container)
        fatSource = try Self.decodeSource(forKey: .fatSource, fallback: decodedSource, in: container)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(caloriesKcal, forKey: .caloriesKcal)
        try container.encode(proteinGrams, forKey: .proteinGrams)
        try container.encode(carbsGrams, forKey: .carbsGrams)
        try container.encode(fatGrams, forKey: .fatGrams)
        try container.encode(targetCaloriesKcal, forKey: .targetCaloriesKcal)
        try container.encode(targetProteinGrams, forKey: .targetProteinGrams)
        try container.encode(source, forKey: .source)
        try container.encode(caloriesSource, forKey: .caloriesSource)
        try container.encode(proteinSource, forKey: .proteinSource)
        try container.encode(carbsSource, forKey: .carbsSource)
        try container.encode(fatSource, forKey: .fatSource)
    }

    public var measuredCaloriesKcal: Int? {
        caloriesSource != nil ? caloriesKcal : nil
    }

    public var measuredProteinGrams: Double? {
        proteinSource != nil ? proteinGrams : nil
    }

    public var measuredCarbsGrams: Double? {
        carbsSource != nil ? carbsGrams : nil
    }

    public var measuredFatGrams: Double? {
        fatSource != nil ? fatGrams : nil
    }

    public var nutrientSources: Set<DataSourceKind> {
        Set([caloriesSource, proteinSource, carbsSource, fatSource].compactMap(\.self))
    }

    public var hasFitatuNutrients: Bool {
        nutrientSources.contains(.fitatuViaHealthKit)
    }

    public var isMixedSource: Bool {
        nutrientSources.count > 1
    }

    private static func decodeSource(
        forKey key: CodingKeys,
        fallback: DataSourceKind,
        in container: KeyedDecodingContainer<CodingKeys>
    ) throws -> DataSourceKind? {
        guard container.contains(key) else { return fallback }
        return try container.decodeIfPresent(DataSourceKind.self, forKey: key)
    }
}
