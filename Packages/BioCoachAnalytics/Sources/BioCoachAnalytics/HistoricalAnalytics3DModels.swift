public import Foundation

public enum AnalyticsTimeRange: String, Codable, CaseIterable, Identifiable, Sendable {
    case week
    case month
    case quarter
    case year
    case all

    public var id: String {
        rawValue
    }

    public var shortLabel: String {
        switch self {
        case .week: "7D"
        case .month: "30D"
        case .quarter: "90D"
        case .year: "1Y"
        case .all: "All"
        }
    }

    public var dayCount: Int? {
        switch self {
        case .week: 7
        case .month: 30
        case .quarter: 90
        case .year: 365
        case .all: nil
        }
    }

    public func cutoffDate(from referenceDate: Date, calendar: Calendar) -> Date? {
        guard let days = dayCount else { return nil }
        let startOfToday = calendar.startOfDay(for: referenceDate)
        return calendar.date(byAdding: .day, value: -(days - 1), to: startOfToday)
    }
}

public enum AnalyticsLens: String, Codable, CaseIterable, Identifiable, Sendable {
    case training
    case recovery
    case nutrition
    case body

    public var id: String {
        rawValue
    }

    public var title: String {
        switch self {
        case .training: "Training"
        case .recovery: "Recovery"
        case .nutrition: "Nutrition"
        case .body: "Body"
        }
    }

    public var systemImage: String {
        switch self {
        case .training: "dumbbell.fill"
        case .recovery: "heart.text.square.fill"
        case .nutrition: "drop.fill"
        case .body: "figure.arms.open"
        }
    }
}

public struct HistoricalAnalyticsLensReport: Equatable, Sendable {
    public let lens: AnalyticsLens
    public let range: AnalyticsTimeRange
    public let sceneTitle: String
    public let sceneSubtitle: String
    public let xAxisLabel: String
    public let yAxisLabel: String
    public let zAxisLabel: String
    public let rowLabels: [String]
    public let columnLabels: [String]
    public let bars: [SurfaceBarPoint]
    public let scatterPoints: [ScatterPoint3D]
    public let kpis: [AnalyticsKPI]
    public let trendSeries: [AnalyticsSeriesPoint]
    public let primarySeriesName: String
    public let secondarySeriesName: String?
    public let summaryInsight: String

    public var isEmpty: Bool {
        bars.isEmpty && scatterPoints.isEmpty && trendSeries.isEmpty
    }

    public init(
        lens: AnalyticsLens,
        range: AnalyticsTimeRange,
        sceneTitle: String,
        sceneSubtitle: String,
        xAxisLabel: String,
        yAxisLabel: String,
        zAxisLabel: String,
        rowLabels: [String],
        columnLabels: [String],
        bars: [SurfaceBarPoint],
        scatterPoints: [ScatterPoint3D],
        kpis: [AnalyticsKPI],
        trendSeries: [AnalyticsSeriesPoint],
        primarySeriesName: String,
        secondarySeriesName: String?,
        summaryInsight: String
    ) {
        self.lens = lens
        self.range = range
        self.sceneTitle = sceneTitle
        self.sceneSubtitle = sceneSubtitle
        self.xAxisLabel = xAxisLabel
        self.yAxisLabel = yAxisLabel
        self.zAxisLabel = zAxisLabel
        self.rowLabels = rowLabels
        self.columnLabels = columnLabels
        self.bars = bars
        self.scatterPoints = scatterPoints
        self.kpis = kpis
        self.trendSeries = trendSeries
        self.primarySeriesName = primarySeriesName
        self.secondarySeriesName = secondarySeriesName
        self.summaryInsight = summaryInsight
    }
}
