#if canImport(HealthKit) && os(iOS)
    import Foundation
    import HealthKit

    extension HealthKitCoachSample {
        mutating func setPrescriptionValues(_ prescription: HKVisionPrescription) {
            attributes = [
                "issued_at": prescription.dateIssued.ISO8601Format(),
                "expires_at": prescription.expirationDate?.ISO8601Format(),
            ].compactMapValues { $0 }
            values = Self.visionValues(prescription)
        }

        static func audiogramPoints(_ sample: HKAudiogramSample) -> [[String: Double]]? {
            guard #available(iOS 18.1, *) else { return nil }
            return sample.sensitivityPoints.flatMap { point in
                let hz = point.frequency.doubleValue(for: .hertz())
                return point.tests.map { test in
                    [
                        "frequency_hz": hz,
                        "sensitivity_dbhl": test.sensitivity.doubleValue(for: .decibelHearingLevel()),
                        "side": Double(test.side.rawValue),
                        "conduction_type": Double(test.type.rawValue),
                    ]
                }
            }
        }

        private static func visionValues(_ prescription: HKVisionPrescription) -> [String: Double] {
            let lenses: [String: HKLensSpecification?]
            if let glasses = prescription as? HKGlassesPrescription {
                lenses = ["right": glasses.rightEye, "left": glasses.leftEye]
            } else if let contacts = prescription as? HKContactsPrescription {
                lenses = ["right": contacts.rightEye, "left": contacts.leftEye]
            } else {
                return [:]
            }
            var result: [String: Double] = [:]
            for (side, lens) in lenses.compactMapValues({ $0 }) {
                result["\(side)_sphere_D"] = lens.sphere.doubleValue(for: .diopter())
                result["\(side)_cylinder_D"] = lens.cylinder?.doubleValue(for: .diopter())
                result["\(side)_axis_degrees"] = lens.axis?.doubleValue(for: .degreeAngle())
                result["\(side)_add_power_D"] = lens.addPower?.doubleValue(for: .diopter())
            }
            return result
        }
    }
#endif
