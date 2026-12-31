/// Whether higher values, lower values, or a target window represent better health outcomes.
public enum MetricDirectionality: String, Equatable, Sendable {
    case higherIsBetter
    case lowerIsBetter
    case targetRange

    public var shortLabel: String {
        switch self {
        case .higherIsBetter: "Higher is better"
        case .lowerIsBetter: "Lower is better"
        case .targetRange: "Target zone"
        }
    }

    public var arrowSymbol: String {
        switch self {
        case .higherIsBetter: "arrow.up"
        case .lowerIsBetter: "arrow.down"
        case .targetRange: "target"
        }
    }
}

/// Qualitative evaluation band for a score or health metric.
public enum MetricHealthBand: String, Equatable, Sendable {
    case optimal
    case steady
    case needsFocus
    case noData

    public var label: String {
        switch self {
        case .optimal: "Good"
        case .steady: "Steady"
        case .needsFocus: "Focus"
        case .noData: "No data"
        }
    }
}

/// Actionable interpretation of a single tracked metric with directionality and baseline delta.
public struct HealthMetricInsight: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let valueText: String
    public let subtitle: String
    public let directionality: MetricDirectionality
    public let band: MetricHealthBand
    public let deltaText: String?
    public let isPositiveTrend: Bool?

    public init(
        id: String,
        title: String,
        valueText: String,
        subtitle: String,
        directionality: MetricDirectionality,
        band: MetricHealthBand,
        deltaText: String? = nil,
        isPositiveTrend: Bool? = nil
    ) {
        self.id = id
        self.title = title
        self.valueText = valueText
        self.subtitle = subtitle
        self.directionality = directionality
        self.band = band
        self.deltaText = deltaText
        self.isPositiveTrend = isPositiveTrend
    }
}
