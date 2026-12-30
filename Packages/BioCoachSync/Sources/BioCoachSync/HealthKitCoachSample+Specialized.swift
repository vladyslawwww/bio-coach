#if canImport(HealthKit) && os(iOS)
    import Foundation
    import HealthKit

    extension HealthKitCoachSample {
        mutating func setSpecializedValues(for sample: HKSample) {
            if let state = sample as? HKStateOfMind {
                setStateOfMindValues(state)
            } else if let ecg = sample as? HKElectrocardiogram {
                setECGValues(ecg)
            } else if let audiogram = sample as? HKAudiogramSample {
                points = Self.audiogramPoints(audiogram)
            } else if let prescription = sample as? HKVisionPrescription {
                setPrescriptionValues(prescription)
            } else if let record = sample as? HKClinicalRecord {
                attributes = [
                    "display_name": record.displayName,
                    "resource_type": record.fhirResource?.resourceType.rawValue,
                ].compactMapValues { $0 }
            } else if let assessment = sample as? HKScoredAssessment {
                values["score"] = Double(assessment.score)
            } else if let series = sample as? HKSeriesSample {
                values["point_count"] = Double(series.count)
            }
        }

        private mutating func setStateOfMindValues(_ state: HKStateOfMind) {
            values["valence"] = state.valence
            values["kind"] = Double(state.kind.rawValue)
            classifications = [
                "labels": state.labels.map(\.rawValue),
                "associations": state.associations.map(\.rawValue),
            ]
        }

        private mutating func setECGValues(_ sample: HKElectrocardiogram) {
            values["classification"] = Double(sample.classification.rawValue)
            values["average_heart_rate_bpm"] = sample.averageHeartRate?.doubleValue(
                for: HKUnit.count().unitDivided(by: .minute())
            )
            values["voltage_measurement_count"] = Double(sample.numberOfVoltageMeasurements)
        }
    }
#endif
