import SpindleAnalytics
import SpindleDomain

struct RoutineReminderPlan: Equatable {
    let config: DailyRoutineConfig
    let measurements: MeasurementCheckInSnapshot
    let finishedSlots: Set<RoutineSlot>
    let pauses: [RoutinePause]
    /// What is still left today.
    let today: [TodayGlance.Step]
    /// What comes back every day.
    let everyDay: [TodayGlance.Step]

    init(archive: DailyRoutineArchive, input: HistoricalAnalytics3DEngine.Input) {
        let evaluation = DailyRoutineEvaluator.evaluate(archive: archive, input: input)
        let supplements = input.wellnessSnapshot.supplements
        config = archive.config
        measurements = input.measurements
        finishedSlots = evaluation.finishedSlots
        pauses = input.wellnessSnapshot.routinePauses
        today = evaluation.items.filter(\.status.isDueNow).map {
            TodayGlance.Step($0, supplements: supplements)
        }
        everyDay = DailyRoutineEvaluator.list(config, wellness: input.wellnessSnapshot)
            .filter { $0.cadenceDays == 1 }
            .map {
                TodayGlance.Step(.init(item: $0, status: .due, detailText: ""), supplements: supplements)
            }
    }
}
