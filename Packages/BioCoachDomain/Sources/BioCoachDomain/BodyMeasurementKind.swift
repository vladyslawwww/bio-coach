public enum BodyMeasurementKind: String, Codable, CaseIterable, Sendable {
    case weight
    case bodyFatPercent
    case estimatedMuscleMass
    case height
    case neck
    case biceps
    case chest
    case waist
    case hip
    case thigh
    case calf
    case forearm
    case shoulder

    public var unit: String {
        switch self {
        case .weight, .estimatedMuscleMass: "kg"
        case .bodyFatPercent: "%"
        case .height, .neck, .biceps, .chest, .waist, .hip, .thigh, .calf, .forearm, .shoulder: "cm"
        }
    }

    public var displayName: String {
        switch self {
        case .weight: "Weight"
        case .bodyFatPercent: "Body Fat"
        case .estimatedMuscleMass: "Est. Muscle Mass"
        case .height: "Height"
        case .neck: "Neck"
        case .biceps: "Biceps"
        case .chest: "Chest"
        case .waist: "Waist"
        case .hip: "Hip"
        case .thigh: "Thigh"
        case .calf: "Calf"
        case .forearm: "Forearm"
        case .shoulder: "Shoulder"
        }
    }

    public func accepts(_ value: Double) -> Bool {
        guard value.isFinite, value > 0 else { return false }
        switch self {
        case .bodyFatPercent: return value <= 100
        case .height: return (20 ... 300).contains(value)
        default: return true
        }
    }
}

public enum BodyFatTapeMethod: String, Codable, CaseIterable, Sendable {
    case navyMen = "navy_men"
    case navyWomen = "navy_women"
}
