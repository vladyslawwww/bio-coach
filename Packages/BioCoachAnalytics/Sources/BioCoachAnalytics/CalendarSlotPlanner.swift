public import BioCoachDomain
import Foundation

/// Deterministic calendar slot planner finding free gym and walking windows around busy times.
public struct CalendarSlotPlanner: Sendable {
    public init() {}

    /// Merges overlapping, touching, and nested busy windows after applying buffer minutes.
    public func mergeBusyWindows(
        _ windows: [CalendarBusyWindow],
        bufferMinutes: Int
    ) -> [CalendarTimeInterval] {
        guard !windows.isEmpty else { return [] }

        let bufferSeconds = Double(max(0, bufferMinutes) * 60)
        let bufferedIntervals: [CalendarTimeInterval] = windows.map { window in
            let start = window.startDate.addingTimeInterval(-bufferSeconds)
            let end = window.endDate.addingTimeInterval(bufferSeconds)
            return CalendarTimeInterval(startDate: start, endDate: end)
        }.sorted(by: { $0.startDate.compare($1.startDate) == .orderedAscending })

        var merged: [CalendarTimeInterval] = []
        for interval in bufferedIntervals {
            guard let last = merged.last else {
                merged.append(interval)
                continue
            }

            if last.endDate >= interval.startDate {
                let extendedEnd = max(last.endDate, interval.endDate)
                merged[merged.count - 1] = CalendarTimeInterval(
                    startDate: last.startDate,
                    endDate: extendedEnd
                )
            } else {
                merged.append(interval)
            }
        }

        return merged
    }

    /// Computes free intervals during active planning hours before sleep wind-down cutoff.
    public func findFreeIntervals(
        request: CalendarPlanRequest,
        busyWindows: [CalendarBusyWindow]
    ) -> [CalendarTimeInterval] {
        var calendar = Calendar(identifier: .gregorian)
        calendar
            .timeZone = TimeZone(identifier: request.timeZoneIdentifier) ?? TimeZone(secondsFromGMT: 0) ??
            TimeZone.gmt

        let startOfDay = calendar.startOfDay(for: request.targetDate)
        let planningStart = startOfDay.addingTimeInterval(request.dayStartHour24 * 3600.0)
        let planningEnd = startOfDay.addingTimeInterval(request.dayEndHour24 * 3600.0)
        let windDownCutoff = startOfDay.addingTimeInterval(request.sleepWindDownHour24 * 3600.0)

        let effectiveEnd = min(planningEnd, windDownCutoff)
        let mergedBusy = mergeBusyWindows(busyWindows, bufferMinutes: request.bufferMinutes)

        var freeIntervals: [CalendarTimeInterval] = []
        var currentStart = planningStart

        for busy in mergedBusy {
            guard busy.startDate < effectiveEnd else { break }
            if busy.startDate > currentStart {
                freeIntervals.append(CalendarTimeInterval(startDate: currentStart, endDate: busy.startDate))
            }
            currentStart = max(currentStart, busy.endDate)
        }

        if currentStart < effectiveEnd {
            freeIntervals.append(CalendarTimeInterval(startDate: currentStart, endDate: effectiveEnd))
        }

        return freeIntervals
    }

    /// Recommends a gym workout slot or 15-minute MVS fallback.
    public func recommendGymSlot(
        request: CalendarPlanRequest,
        busyWindows: [CalendarBusyWindow]
    ) -> CalendarSlotRecommendation {
        let freeIntervals = findFreeIntervals(request: request, busyWindows: busyWindows)
        let explanation = "No \(request.preferredGymDurationMinutes)-minute gym slot fits. "
            + "Protected momentum with a 15-minute Minimum Viable Session."
        return findSlot(
            freeIntervals: freeIntervals,
            request: request,
            preferredDuration: request.preferredGymDurationMinutes,
            kind: .gym,
            mvsExplanation: explanation
        )
    }

    /// Recommends a walking slot.
    public func recommendWalkSlot(
        request: CalendarPlanRequest,
        busyWindows: [CalendarBusyWindow]
    ) -> CalendarSlotRecommendation {
        let freeIntervals = findFreeIntervals(request: request, busyWindows: busyWindows)
        let explanation = "No \(request.preferredWalkDurationMinutes)-minute walk slot fits. "
            + "Suggested 15-minute walk to protect movement."
        return findSlot(
            freeIntervals: freeIntervals,
            request: request,
            preferredDuration: request.preferredWalkDurationMinutes,
            kind: .walk,
            mvsExplanation: explanation
        )
    }

    /// Complete day planning returning both gym and walk recommendations plus free intervals.
    public func planDay(
        request: CalendarPlanRequest,
        busyWindows: [CalendarBusyWindow]
    ) -> CalendarDayPlanResult {
        let freeIntervals = findFreeIntervals(request: request, busyWindows: busyWindows)
        let gymRecommendation = recommendGymSlot(request: request, busyWindows: busyWindows)
        let walkRecommendation = recommendWalkSlot(request: request, busyWindows: busyWindows)

        return CalendarDayPlanResult(
            gymRecommendation: gymRecommendation,
            walkRecommendation: walkRecommendation,
            freeIntervals: freeIntervals
        )
    }

    private func findSlot(
        freeIntervals: [CalendarTimeInterval],
        request: CalendarPlanRequest,
        preferredDuration: Int,
        kind: PlannedActivityKind,
        mvsExplanation: String
    ) -> CalendarSlotRecommendation {
        if let fullInterval = freeIntervals.first(where: { $0.durationMinutes >= preferredDuration }) {
            let start = fullInterval.startDate
            let end = start.addingTimeInterval(Double(preferredDuration * 60))
            let block = PlannedActivityBlock(
                id: deterministicBlockId(on: start, kind: kind),
                activityKind: kind,
                startDate: start,
                endDate: end,
                createdAt: request.targetDate
            )
            return .slot(block)
        }

        if
            request.allowMVSFallback,
            let mvsInterval = freeIntervals.first(where: { $0.durationMinutes >= 15 })
        {
            let start = mvsInterval.startDate
            let end = start.addingTimeInterval(15.0 * 60.0)
            let block = PlannedActivityBlock(
                id: deterministicBlockId(on: start, kind: .minimumViableSession),
                activityKind: .minimumViableSession,
                startDate: start,
                endDate: end,
                createdAt: request.targetDate
            )
            return .mvsFallback(block: block, explanation: mvsExplanation)
        }

        return .noFit(reason: "No free window of at least 15 minutes found before sleep wind-down cutoff.")
    }

    private func deterministicBlockId(on date: Date, kind: PlannedActivityKind) -> UUID {
        let epoch = Int(date.timeIntervalSince1970)
        let kindCode = switch kind {
        case .gym: 1
        case .walk: 2
        case .minimumViableSession: 3
        }
        let uuidString = String(format: "00000000-0000-0000-%04x-%012x", kindCode, max(0, epoch))
        let fallback = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))
        return UUID(uuidString: uuidString) ?? fallback
    }
}
