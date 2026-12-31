import BioCoachDomain

extension BodyMeasurementKind {
    var coachField: String {
        switch self {
        case .weight: "weight_kg"
        case .bodyFatPercent: "body_fat_percent"
        case .estimatedMuscleMass: "estimated_muscle_mass_kg"
        case .height: "height_cm"
        case .neck: "neck_cm"
        case .biceps: "biceps_cm"
        case .chest: "chest_cm"
        case .waist: "waist_cm"
        case .hip, .thigh, .calf, .forearm, .shoulder: "\(rawValue)_cm"
        }
    }
}
