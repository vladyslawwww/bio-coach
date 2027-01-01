import Foundation

/// Typed validation errors for domain invariants.
public enum DomainValidationError: Error, Equatable, Sendable {
    case emptyExerciseName
    case emptyRoutineItemTitle
    case emptyRoutineItemID
    case negativeLoad(Double)
    case nonPositiveReps(Int)
    case outOfRange(field: String, value: Int, min: Int, max: Int)
    case invalidBodyGoal
    case invalidConditioningSession
    case invalidClewHealthRecord
    case invalidNutritionTargetAgreement
    case nonPositiveAmount(Int)
    case invalidCaffeineServingVolume(Int)
    case emptySupplementName
    case emptySupplementAmount
    case invalidScheduledMinute(Int)
    case supplementScheduleNotConfigured
    case invalidRoutinePauseRange
    case invalidMeasurementSchedule
    case invalidBodyMeasurement
    case emptyFoodName
    case invalidFoodAmount
    case invalidFoodFacts
}
