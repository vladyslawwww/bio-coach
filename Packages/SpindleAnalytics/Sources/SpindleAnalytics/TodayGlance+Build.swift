import Foundation
public import SpindleDomain

public extension TodayGlance {
    /// Today and tomorrow, so a widget still knows the steps before the app is opened in the morning.
    static func upcoming(
        archive: DailyRoutineArchive, input: HistoricalAnalytics3DEngine.Input, look: SkyLook
    ) -> [Self] {
        let calendar = input.calendar
        let today = Self(archive: archive, input: input, look: look)
        guard
            let tomorrow = calendar.date(
                byAdding: .day, value: 1, to: calendar.startOfDay(for: input.referenceDate)
            )
        else { return [today] }
        let next = HistoricalAnalytics3DEngine.Input(
            workouts: input.workouts,
            healthSnapshots: input.healthSnapshots,
            wellnessSnapshot: input.wellnessSnapshot,
            measurements: input.measurements,
            cardio: input.cardio,
            referenceDate: tomorrow,
            calendar: calendar
        )
        return [today, Self(archive: archive, input: next, look: look)]
    }

    init(archive: DailyRoutineArchive, input: HistoricalAnalytics3DEngine.Input, look: SkyLook = .day) {
        let calendar = input.calendar
        let now = input.referenceDate
        let wellness = input.wellnessSnapshot
        let routine = DailyRoutineEvaluator.evaluate(archive: archive, input: input)
        let isPaused = wellness.pause(on: now, calendar: calendar) != nil
        let day = SpindleDay.build(
            input: input, routine: routine, thresholds: archive.config.pillarThresholds
        )
        self.init(
            dayID: routine.dayID,
            isPaused: isPaused,
            steps: isPaused ? [] : routine.items.filter(\.status.isDueNow).map {
                Step($0, supplements: wellness.supplements)
            },
            goals: day.bands.map(Goal.init),
            water: Water(wellness, on: now, calendar: calendar),
            slotStarts: Self.slotStarts(archive.config, on: now, calendar: calendar),
            look: look
        )
    }

    private static func slotStarts(
        _ config: DailyRoutineConfig, on date: Date, calendar: Calendar
    ) -> [SlotStart] {
        let start = calendar.startOfDay(for: date)
        let hours = [config.morningStartHour, config.daytimeStartHour, config.eveningStartHour]
        let dates = hours.compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: date) }
        return ([start] + dates.filter { $0 > start }).map {
            SlotStart(slot: config.activeSlot(at: $0, calendar: calendar), date: $0)
        }
    }
}

public extension TodayGlance.Step {
    init(_ item: EvaluatedRoutineItem, supplements: [SupplementSchedule]) {
        let kind = item.item.kind
        let slots = kind.supplementSlots
        self.init(
            id: item.id,
            title: item.item.title,
            detail: item.detailText,
            kind: kind,
            slot: item.item.slot,
            finishesWithTap: kind.needsNoInput
                && (slots.isEmpty || supplements.contains { slots.contains($0.timingSlot) })
        )
    }
}

extension TodayGlance.Goal {
    init(_ band: SpindleBand) {
        self.init(pillar: band.pillar, progress: band.progress, reading: band.reading)
    }
}

extension TodayGlance.Water {
    init(_ wellness: WellnessRoutineSnapshot, on day: Date, calendar: Calendar) {
        self.init(
            loggedMillilitres: wellness.waterLogs.filter { calendar.isDate($0.loggedAt, inSameDayAs: day) }
                .reduce(0) { $0 + $1.effectiveHydrationMillilitres },
            routine: wellness.waterRoutine
        )
    }
}
