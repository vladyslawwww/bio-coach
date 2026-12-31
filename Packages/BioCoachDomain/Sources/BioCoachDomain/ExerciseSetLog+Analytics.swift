public extension ExerciseSetLog {
    /// Hypertrophy stimulus quality (0.0...1.0) favoring 0...3 RIR with high MMC and tension.
    var stimulusQuality: Double {
        let rirFactor = rir <= 3 ? 1.0 : max(0.2, 1.0 - Double(rir - 3) * 0.25)
        let mmcFactor = Double(mindMuscleConnection) / 5.0
        let tensionFactor = Double(perceivedTension) / 5.0
        return (rirFactor * 0.45) + (mmcFactor * 0.25) + (tensionFactor * 0.30)
    }

    /// Epley estimated 1RM in kilograms (always finite).
    var estimatedOneRepMaxKg: Double {
        guard reps > 1 else {
            return loadKg
        }
        let value = loadKg * (1.0 + Double(reps) / 30.0)
        return value.isFinite ? value : .greatestFiniteMagnitude
    }

    /// Total set tonnage in kilograms (`loadKg * reps`, always finite).
    var setVolumeKg: Double {
        let value = loadKg * Double(reps)
        return value.isFinite ? value : .greatestFiniteMagnitude
    }
}
