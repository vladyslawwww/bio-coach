/// Pour-over recipe and editable caffeine estimate for a V60 serving.
public struct V60Serving: Codable, Equatable, Sendable {
    public static let volumes = 1 ... 2000
    public static let defaultMillilitres = 200
    public let millilitres: Int

    public init?(millilitres: Int) {
        guard Self.volumes.contains(millilitres) else { return nil }
        self.millilitres = millilitres
    }

    private enum CodingKeys: String, CodingKey { case millilitres }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let volume = try container.decode(Int.self, forKey: .millilitres)
        guard let serving = Self(millilitres: volume) else {
            throw DomainValidationError.invalidCaffeineServingVolume(volume)
        }
        self = serving
    }

    public var coffeeGrams: Double {
        Double(millilitres) * 0.06
    }

    /// EFSA lists 90 mg per 200 mL of filter coffee as an example serving.
    public var estimatedCaffeineMilligrams: Int {
        max(1, Int((Double(millilitres) * 0.45).rounded()))
    }
}
