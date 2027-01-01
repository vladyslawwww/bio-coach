public import Foundation

/// Identifies the block position that launched a recoverable workout draft.
public struct PlannedMesocycleSession: Codable, Equatable, Sendable {
    public let planID: UUID
    public let template: MesocycleSplitTemplate
    public let week: Int
    public let dayIndex: Int

    public init(plan: MesocyclePlan, day: MesocycleDay) {
        planID = plan.id
        template = plan.template
        week = plan.currentWeek
        dayIndex = day.dayIndex
    }

    public func matches(_ plan: MesocyclePlan) -> Bool {
        !plan.isCompleted && planID == plan.id && template == plan.template
            && week == plan.currentWeek && dayIndex == plan.nextDay?.dayIndex
    }
}
