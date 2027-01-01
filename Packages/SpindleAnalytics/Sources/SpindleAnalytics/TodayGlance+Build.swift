import Foundation
public import SpindleDomain

public extension TodayGlance {
    /// Today and tomorrow, so a widget still knows the steps before the app is opened in the morning.
    static func upcoming(
        archive: DailyRoutineArchive, input: HistoricalAnalytics3DEngine.Input, look: SkyLook, isCalm: Bool
    ) -> [Self] {
        let calendar = input.calendar
        let today = Self(archive: archive, input: input, look: look, isCalm: isCalm)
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
        return [today, Self(archive: archive, input: next, look: look, isCalm: isCalm)]
    }

    init(
        archive: DailyRoutineArchive,
        input: HistoricalAnalytics3DEngine.Input,
        look: SkyLook = .day,
        isCalm: Bool = false
    ) {
        let routine = DailyRoutineEvaluator.evaluate(archive: archive, input: input)
        let day = SpindleDay.build(
            input: input, routine: routine, thresholds: archive.config.pillarThresholds
        )
        self.init(
            bands: day.bands,
            routine: routine,
            input: input,
            slotStarts: Self.slotStarts(archive.config, on: input.referenceDate, calendar: input.calendar),
            look: look,
            isCalm: isCalm
        )
    }

    /// The day screen, widgets and Watch are all built here, so they cannot disagree.
    internal init(
        bands: [SpindleBand],
        routine: DailyRoutineEvaluation,
        input: HistoricalAnalytics3DEngine.Input,
        slotStarts: [SlotStart] = [],
        look: SkyLook = .day,
        isCalm: Bool = false
    ) {
        let wellness = input.wellnessSnapshot
        let isPaused = wellness.pause(on: input.referenceDate, calendar: input.calendar) != nil
        self.init(
            dayID: routine.dayID,
            isPaused: isPaused,
            steps: isPaused ? [] : routine.items.filter(\.status.isDueNow).map {
                Step($0, supplements: wellness.supplements)
            },
            goals: bands.map(Goal.init),
            water: Water(wellness, on: input.referenceDate, calendar: input.calendar),
            slotStarts: slotStarts,
            shortNight: Self.shortNight(input),
            look: look,
            isCalm: isCalm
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
        self.init(pillar: band.pillar, progress: band.progress, reading: band.reading, next: band.next)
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

extension TodayGlance {
    /// Reports last night only when it is well under the reader's own usual, never against a general norm.
    static func shortNight(_ input: HistoricalAnalytics3DEngine.Input) -> String? {
        let calendar = input.calendar
        let todayID = DailyHealthSnapshot.dayIdentifier(for: input.referenceDate, calendar: calendar)
        let earliest = calendar.date(byAdding: .day, value: -14, to: input.referenceDate) ?? input
            .referenceDate
        let earlier = input.healthSnapshots
            .filter { $0.id < todayID && $0.day >= calendar.startOfDay(for: earliest) }
            .compactMap(\.sleep?.durationHours).filter { $0.isFinite && $0 > 0 }
        guard
            earlier.count >= 5,
            let last = input.healthSnapshots.last(where: { $0.id == todayID })?.sleep?.durationHours,
            last.isFinite, last > 0 else { return nil }
        let usual = earlier.reduce(0, +) / Double(earlier.count)
        guard usual - last >= 0.75 else { return nil }
        let gap = SpindleDuration.text(hours: usual - last)
        return "You slept \(SpindleDuration.text(hours: last)), \(gap) under your usual."
    }
}
