import Foundation

public enum ReferenceAgeBand: String, CaseIterable, Sendable {
    case age20To29
    case age30To39
    case age40To49
    case age50To59
    case age60To69
    case age70Plus

    public init?(ageYears: Int) {
        switch ageYears {
        case 20 ... 29: self = .age20To29
        case 30 ... 39: self = .age30To39
        case 40 ... 49: self = .age40To49
        case 50 ... 59: self = .age50To59
        case 60 ... 69: self = .age60To69
        case 70 ... 125: self = .age70Plus
        default: return nil
        }
    }

    public var displayName: String {
        switch self {
        case .age20To29: "20-29"
        case .age30To39: "30-39"
        case .age40To49: "40-49"
        case .age50To59: "50-59"
        case .age60To69: "60-69"
        case .age70Plus: "70+"
        }
    }
}

public enum ReferenceSexCohort: String, CaseIterable, Sendable {
    case male
    case female

    public var displayName: String {
        switch self {
        case .male: "Male"
        case .female: "Female"
        }
    }
}

public enum WaistMeasurementProtocol: String, Sendable {
    case nhanes2017To2018
}

public enum PopulationPercentileBand: Sendable {
    case belowTenth
    case tenthToTwentyFifth
    case twentyFifthToFiftieth
    case fiftiethToSeventyFifth
    case seventyFifthToNinetieth
    case aboveNinetieth

    public var displayName: String {
        switch self {
        case .belowTenth: "Below 10th percentile"
        case .tenthToTwentyFifth: "10th-25th percentile"
        case .twentyFifthToFiftieth: "25th-50th percentile"
        case .fiftiethToSeventyFifth: "50th-75th percentile"
        case .seventyFifthToNinetieth: "75th-90th percentile"
        case .aboveNinetieth: "Above 90th percentile"
        }
    }
}

public struct BodyMetricPercentileResult: Equatable, Sendable {
    public let band: PopulationPercentileBand
    public let sampleSize: Int
    public let ageBand: ReferenceAgeBand
    public let sexCohort: ReferenceSexCohort

    public var source: String {
        "NHANES 2017-2018"
    }

    public var sourceURL: String {
        "https://wwwn.cdc.gov/Nchs/Data/Nhanes/Public/2017/DataFiles/BMX_J.htm"
    }

    public var protocolURL: String {
        "https://wwwn.cdc.gov/nchs/data/nhanes/public/2017/manuals/2017_Anthropometry_Procedures_Manual.pdf"
    }

    public var protocolDescription: String {
        "Waist tape at iliac crest, level and uncompressed, measured at normal expiration"
    }
}

public enum BodyMetricPercentileReference {
    struct WaistReference: Sendable {
        let ageBand: ReferenceAgeBand
        let sexCohort: ReferenceSexCohort
        let sampleSize: Int
        let p10: Double
        let p25: Double
        let p50: Double
        let p75: Double
        let p90: Double
    }

    public static func waistBand(
        valueCentimetres: Double,
        ageBand: ReferenceAgeBand?,
        sexCohort: ReferenceSexCohort?,
        measurementProtocol: WaistMeasurementProtocol?
    ) -> BodyMetricPercentileResult? {
        guard
            valueCentimetres.isFinite,
            valueCentimetres > 0,
            let ageBand,
            let sexCohort,
            measurementProtocol == .nhanes2017To2018,
            let reference = nhanesWaistReferences.first(where: {
                $0.ageBand == ageBand && $0.sexCohort == sexCohort
            }),
            reference.sampleSize >= 100
        else { return nil }

        let band: PopulationPercentileBand = if valueCentimetres < reference.p10 {
            .belowTenth
        } else if valueCentimetres < reference.p25 {
            .tenthToTwentyFifth
        } else if valueCentimetres < reference.p50 {
            .twentyFifthToFiftieth
        } else if valueCentimetres < reference.p75 {
            .fiftiethToSeventyFifth
        } else if valueCentimetres < reference.p90 {
            .seventyFifthToNinetieth
        } else {
            .aboveNinetieth
        }

        return BodyMetricPercentileResult(
            band: band,
            sampleSize: reference.sampleSize,
            ageBand: ageBand,
            sexCohort: sexCohort
        )
    }
}
