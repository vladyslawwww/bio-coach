import Foundation

/// Weekly hard-set thresholds per muscle group (MV, MEV, MAV range, MRV).
public struct VolumeLandmarks: Codable, Equatable, Sendable {
    public let mv: Int
    public let mev: Int
    public let mavLow: Int
    public let mavHigh: Int
    public let mrv: Int

    public init(mv: Int, mev: Int, mavLow: Int, mavHigh: Int, mrv: Int) {
        let clampedMV = max(0, mv)
        let clampedMEV = max(clampedMV, mev)
        let clampedMAVLow = max(clampedMEV, mavLow)
        let clampedMAVHigh = max(clampedMAVLow, mavHigh)
        let clampedMRV = max(clampedMAVHigh, mrv)
        self.mv = clampedMV
        self.mev = clampedMEV
        self.mavLow = clampedMAVLow
        self.mavHigh = clampedMAVHigh
        self.mrv = clampedMRV
    }
}

/// Primary hypertrophy muscle groups with published volume landmark baselines.
public enum MuscleGroup: String, Codable, Equatable, Hashable, Sendable, CaseIterable, Identifiable {
    case chest
    case backLats
    case upperBack
    case quads
    case hamstrings
    case glutes
    case frontDelts
    case sideDelts
    case rearDelts
    case biceps
    case triceps
    case calves
    case abs
    case forearms

    /// Reads the code name ("sideDelts") or the shown name ("Side Delts"), in any case.
    public init?(named name: String) {
        let match = Self.allCases.first {
            [$0.rawValue, $0.displayName].contains { $0.caseInsensitiveCompare(name) == .orderedSame }
        }
        guard let match else { return nil }
        self = match
    }

    public var id: String {
        rawValue
    }

    public var displayName: String {
        switch self {
        case .chest: "Chest"
        case .backLats: "Lats"
        case .upperBack: "Upper Back"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .glutes: "Glutes"
        case .frontDelts: "Front Delts"
        case .sideDelts: "Side Delts"
        case .rearDelts: "Rear Delts"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .calves: "Calves"
        case .abs: "Abs"
        case .forearms: "Forearms"
        }
    }

    /// Science-backed weekly set landmark defaults (MV, MEV, MAV, MRV).
    public var defaultLandmarks: VolumeLandmarks {
        switch self {
        case .chest: VolumeLandmarks(mv: 4, mev: 8, mavLow: 12, mavHigh: 18, mrv: 22)
        case .backLats: VolumeLandmarks(mv: 6, mev: 10, mavLow: 14, mavHigh: 20, mrv: 25)
        case .upperBack: VolumeLandmarks(mv: 4, mev: 8, mavLow: 12, mavHigh: 18, mrv: 22)
        case .quads: VolumeLandmarks(mv: 6, mev: 8, mavLow: 12, mavHigh: 18, mrv: 20)
        case .hamstrings: VolumeLandmarks(mv: 4, mev: 6, mavLow: 10, mavHigh: 16, mrv: 20)
        case .glutes: VolumeLandmarks(mv: 2, mev: 4, mavLow: 8, mavHigh: 14, mrv: 18)
        case .frontDelts: VolumeLandmarks(mv: 0, mev: 2, mavLow: 6, mavHigh: 10, mrv: 14)
        case .sideDelts: VolumeLandmarks(mv: 6, mev: 8, mavLow: 14, mavHigh: 20, mrv: 26)
        case .rearDelts: VolumeLandmarks(mv: 4, mev: 6, mavLow: 12, mavHigh: 18, mrv: 24)
        case .biceps: VolumeLandmarks(mv: 4, mev: 8, mavLow: 14, mavHigh: 20, mrv: 26)
        case .triceps: VolumeLandmarks(mv: 4, mev: 6, mavLow: 10, mavHigh: 14, mrv: 18)
        case .calves: VolumeLandmarks(mv: 6, mev: 8, mavLow: 12, mavHigh: 16, mrv: 20)
        case .abs: VolumeLandmarks(mv: 2, mev: 4, mavLow: 10, mavHigh: 16, mrv: 22)
        case .forearms: VolumeLandmarks(mv: 2, mev: 4, mavLow: 8, mavHigh: 14, mrv: 20)
        }
    }
}
