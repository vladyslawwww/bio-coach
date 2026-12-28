public import BioCoachDomain
import Foundation

/// Circumference equations in USCG COMDTINST 1020.8I. Inputs converted from cm to inches.
public enum CircumferenceBodyFat {
    public static func estimate(
        method: BodyFatTapeMethod,
        measurements: [BodyMeasurementKind: Double]
    ) -> Double? {
        guard
            let height = measurements[.height], BodyMeasurementKind.height.accepts(height),
            let waist = measurements[.waist], BodyMeasurementKind.waist.accepts(waist),
            let neck = measurements[.neck], BodyMeasurementKind.neck.accepts(neck) else { return nil }
        let heightLog = log10(height / 2.54)
        let result: Double
        switch method {
        case .navyMen:
            guard waist > neck else { return nil }
            result = 86.010 * log10((waist - neck) / 2.54) - 70.041 * heightLog + 36.76
        case .navyWomen:
            guard
                let hip = measurements[.hip], BodyMeasurementKind.hip.accepts(hip),
                waist + hip > neck else { return nil }
            result = 163.205 * log10((waist + hip - neck) / 2.54) - 97.684 * heightLog - 78.387
        }
        return BodyMeasurementKind.bodyFatPercent.accepts(result) ? result : nil
    }
}
