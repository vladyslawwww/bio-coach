import BioCoachDomain

extension TrainingSessionCoordinator {
    func validationText(for error: any Error) -> String {
        guard let validation = error as? DomainValidationError else {
            return "Check the set values and try again."
        }
        switch validation {
        case .emptyExerciseName:
            return "Add an exercise name first."
        case .emptyRecoveryReminderAction:
            return "Add a recovery action description first."
        case .invalidRoutinePauseRange, .incompleteRoutinePauseProposal:
            return "Review the routine pause dates and try again."
        case .negativeLoad:
            return "Load cannot be negative."
        case .nonPositiveReps:
            return "Reps must be at least 1."
        case .outOfRange:
            return "Check RIR, MMC, and tension values."
        case .invalidNutritionTargetAgreement:
            return "Nutrition targets and daily bounds must be positive and consistent."
        case .nonPositiveAmount, .invalidCaffeineServingVolume, .emptyRoutineAnchorID, .emptySupplementName,
             .emptySupplementAmount,
             .invalidScheduledMinute, .incompleteSupplementProposal, .waterRoutineNotConfigured,
             .supplementScheduleNotConfigured, .supplementProposalNotFound, .staleSupplementProposal,
             .routinePauseProposalNotFound,
             .invalidMeasurementSchedule, .invalidBodyMeasurement, .invalidMeasurementSelection,
             .invalidConditioningSession, .invalidCoachHealthRecord:
            return "Check the routine details and try again."
        case .invalidMembershipEvidence, .invalidVenueBookingIdentity:
            return "Check the public source and booking details and try again."
        }
    }
}
