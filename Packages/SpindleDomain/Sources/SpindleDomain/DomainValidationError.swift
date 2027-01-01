import Foundation

/// Typed validation errors for domain invariants.
public enum DomainValidationError: Error, Equatable, Sendable {
    case emptyExerciseName
    case emptyRecoveryReminderAction
    case negativeLoad(Double)
    case nonPositiveReps(Int)
    case outOfRange(field: String, value: Int, min: Int, max: Int)
    case invalidConditioningSession
    case invalidCoachHealthRecord
    case invalidNutritionTargetAgreement
    case nonPositiveAmount(Int)
    case invalidCaffeineServingVolume(Int)
    case emptyRoutineAnchorID
    case emptySupplementName
    case emptySupplementAmount
    case invalidScheduledMinute(Int)
    case incompleteSupplementProposal
    case waterRoutineNotConfigured
    case supplementScheduleNotConfigured
    case supplementProposalNotFound
    case staleSupplementProposal
    case invalidRoutinePauseRange
    case incompleteRoutinePauseProposal
    case routinePauseProposalNotFound
    case invalidMeasurementSchedule
    case invalidBodyMeasurement
    case invalidMeasurementSelection
    case invalidMembershipEvidence
    case invalidVenueBookingIdentity
}
