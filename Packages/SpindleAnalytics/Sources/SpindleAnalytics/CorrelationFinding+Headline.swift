public import SpindleDomain

public extension CorrelationFinding {
    /// What was seen, the way a person would say it. Rates stay in `outcomeSummary`, for Clew.
    var headline: String {
        // mutant-equivalent: a finding without a difference is never made
        let isMore = effectDelta > 0
        return switch id {
        case "late-bedtime-gym-skip": "After late nights you train less often."
        case "late-bedtime-rir":
            isMore ? "After late nights you stop your sets earlier."
                : "After late nights you push your sets further."
        case "protein-strength":
            isMore ? "You lift more after days with enough protein."
                : "You lift less after days with enough protein."
        case "low-mood-training":
            isMore ? "After a low mood you train less often." : "After a low mood you train more often."
        case "high-stress-training":
            isMore ? "After a stressful day you train less often."
                : "After a stressful day you train more often."
        default: "\(triggerSummary)."
        }
    }
}
