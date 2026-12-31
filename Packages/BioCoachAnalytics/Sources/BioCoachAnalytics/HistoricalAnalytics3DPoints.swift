public import Foundation

public struct SurfaceBarPoint: Identifiable, Equatable, Sendable {
    public let id: String
    public let rowIndex: Int
    public let columnIndex: Int
    public let rowLabel: String
    public let columnLabel: String
    public let normalizedHeight: Double
    public let intensity: Double
    public let headline: String
    public let detail: String
    public let pillarTag: String

    public init(
        id: String,
        rowIndex: Int,
        columnIndex: Int,
        rowLabel: String,
        columnLabel: String,
        normalizedHeight: Double,
        intensity: Double,
        headline: String,
        detail: String,
        pillarTag: String
    ) {
        self.id = id
        self.rowIndex = rowIndex
        self.columnIndex = columnIndex
        self.rowLabel = rowLabel
        self.columnLabel = columnLabel
        self.normalizedHeight = min(max(normalizedHeight, 0), 1)
        self.intensity = min(max(intensity, 0), 1)
        self.headline = headline
        self.detail = detail
        self.pillarTag = pillarTag
    }
}

public struct ScatterPoint3D: Identifiable, Equatable, Sendable {
    public let id: String
    public let axisX: Double
    public let axisY: Double
    public let axisZ: Double
    public let headline: String
    public let detail: String
    public let pillarTag: String

    public init(
        id: String,
        axisX: Double,
        axisY: Double,
        axisZ: Double,
        headline: String,
        detail: String,
        pillarTag: String
    ) {
        self.id = id
        self.axisX = min(max(axisX, 0), 1)
        self.axisY = min(max(axisY, 0), 1)
        self.axisZ = min(max(axisZ, 0), 1)
        self.headline = headline
        self.detail = detail
        self.pillarTag = pillarTag
    }
}

public struct AnalyticsKPI: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let value: String
    public let subtitle: String?
    public let pillarTag: String
    public let numericValue: Double?
    public let unit: String?

    public init(
        id: String,
        title: String,
        value: String,
        subtitle: String? = nil,
        pillarTag: String,
        numericValue: Double? = nil,
        unit: String? = nil
    ) {
        self.id = id
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.pillarTag = pillarTag
        self.numericValue = numericValue
        self.unit = unit
    }
}

public struct AnalyticsSeriesPoint: Identifiable, Equatable, Sendable {
    public let id: String
    public let date: Date
    public let label: String
    public let primaryValue: Double
    public let secondaryValue: Double?

    public init(
        id: String,
        date: Date,
        label: String,
        primaryValue: Double,
        secondaryValue: Double? = nil
    ) {
        self.id = id
        self.date = date
        self.label = label
        self.primaryValue = primaryValue
        self.secondaryValue = secondaryValue
    }
}

public struct WeightTrendPoint: Identifiable, Equatable, Sendable {
    public let id: String
    public let date: Date
    public let scaleWeightKg: Double
    public let trendWeightKg: Double

    public init(id: String, date: Date, scaleWeightKg: Double, trendWeightKg: Double) {
        self.id = id
        self.date = date
        self.scaleWeightKg = scaleWeightKg
        self.trendWeightKg = trendWeightKg
    }
}
