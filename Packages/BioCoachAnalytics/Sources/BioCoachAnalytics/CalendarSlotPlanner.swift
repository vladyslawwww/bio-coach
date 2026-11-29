public import BioCoachDomain
public import Foundation

/// Deterministic calendar slot planner finding non-overlapping gym and walking windows around busy times.
public struct CalendarSlotPlanner: Sendable {
    public init() {}

    /// Resolves a local wall-clock hour/minute on the given date using DST-safe calendar components.
    public func resolveLocalTime(
        hour: Int,
        minute: Int,
        on targetDate: Date,
        timeZoneIdentifier: String
    ) -> Date {
        CalendarWallClockResolver.resolveLocalTime(
            hour: hour,
            minute: minute,
            on: targetDate,
            timeZoneIdentifier: timeZoneIdentifier
        )
    }

    /// Active planning window `[planningStart, min(planningEnd, windDownCutoff)]` in the request's time zone.
    public func planningWindow(for request: CalendarPlanRequest) -> CalendarTimeInterval {
        let calendar = CalendarWallClockResolver.makeCalendar(timeZoneIdentifier: request.timeZoneIdentifier)
        let start = CalendarWallClockResolver.resolveHour24(
            request.dayStartHour24,
            on: request.targetDate,
            calendar: calendar
        )
        let end = CalendarWallClockResolver.resolveHour24(
            request.dayEndHour24,
            on: request.targetDate,
            calendar: calendar
        )
        let windDown = CalendarWallClockResolver.resolveHour24(
            request.sleepWindDownHour24,
            on: request.targetDate,
            calendar: calendar
        )
        return CalendarTimeInterval(
            validatedStartDate: start,
            validatedEndDate: max(start, min(end, windDown))
        )
    }

    private func planningWindow(
        for request: CalendarPlanRequest,
        cutoffDate: Date?
    ) -> CalendarTimeInterval {
        let window = planningWindow(for: request)
        guard let cutoffDate else {
            return window
        }
        guard cutoffDate < window.endDate else {
            return CalendarTimeInterval(
                validatedStartDate: window.endDate,
                validatedEndDate: window.endDate
            )
        }
        let start = max(window.startDate, cutoffDate)
        return CalendarTimeInterval(
            validatedStartDate: start,
            validatedEndDate: window.endDate
        )
    }

    /// Buffer-expanded fetch range so events just outside planning hours whose buffers cross in are included.
    public func fetchRange(for request: CalendarPlanRequest) -> CalendarTimeInterval {
        let window = planningWindow(for: request)
        guard window.endDate > window.startDate else { return window }
        let bufferSeconds = Double(safeBufferMinutes(request.bufferMinutes)) * 60.0
        return CalendarTimeInterval(
            validatedStartDate: window.startDate.addingTimeInterval(-bufferSeconds),
            validatedEndDate: window.endDate.addingTimeInterval(bufferSeconds)
        )
    }

    /// Merges overlapping, touching, and nested busy windows after applying clamped buffer minutes.
    public func mergeBusyWindows(
        _ windows: [CalendarBusyWindow],
        bufferMinutes: Int
    ) -> [CalendarTimeInterval] {
        guard !windows.isEmpty else { return [] }
        let bufferSeconds = Double(safeBufferMinutes(bufferMinutes)) * 60.0
        let buffered = windows.map { window in
            CalendarTimeInterval(
                validatedStartDate: window.startDate.addingTimeInterval(-bufferSeconds),
                validatedEndDate: window.endDate.addingTimeInterval(bufferSeconds)
            )
        }
        return mergeIntervals(buffered)
    }

    /// Computes free intervals during active planning hours before wind-down cutoff.
    public func findFreeIntervals(
        request: CalendarPlanRequest,
        busyWindows: [CalendarBusyWindow],
        existingBlocks: [PlannedActivityBlock] = [],
        cutoffDate: Date? = nil
    ) -> [CalendarTimeInterval] {
        let window = planningWindow(for: request, cutoffDate: cutoffDate)
        guard window.endDate > window.startDate else { return [] }

        let bufferedBusy = mergeBusyWindows(busyWindows, bufferMinutes: request.bufferMinutes)
        let reserved = existingBlocks.map {
            CalendarTimeInterval(validatedStartDate: $0.startDate, validatedEndDate: $0.endDate)
        }
        let occupied = mergeIntervals(bufferedBusy + reserved)

        var freeIntervals: [CalendarTimeInterval] = []
        var cursor = window.startDate
        for block in occupied {
            guard block.startDate < window.endDate else { break }
            if block.startDate > cursor {
                freeIntervals.append(
                    CalendarTimeInterval(validatedStartDate: cursor, validatedEndDate: block.startDate)
                )
            }
            cursor = max(cursor, block.endDate)
        }
        if cursor < window.endDate {
            freeIntervals.append(
                CalendarTimeInterval(validatedStartDate: cursor, validatedEndDate: window.endDate)
            )
        }
        return freeIntervals
    }

    /// Recommends a gym workout slot or 15-minute Minimum Viable Session fallback.
    public func recommendGymSlot(
        request: CalendarPlanRequest,
        busyWindows: [CalendarBusyWindow],
        existingBlocks: [PlannedActivityBlock] = [],
        cutoffDate: Date? = nil
    ) -> CalendarSlotRecommendation {
        let free = findFreeIntervals(
            request: request,
            busyWindows: busyWindows,
            existingBlocks: existingBlocks,
            cutoffDate: cutoffDate
        )
        return selectGymSlot(from: free, request: request)
    }

    /// Recommends a walking slot or shorter 15-minute walk fallback preserving `.walk` identity.
    public func recommendWalkSlot(
        request: CalendarPlanRequest,
        busyWindows: [CalendarBusyWindow],
        existingBlocks: [PlannedActivityBlock] = [],
        cutoffDate: Date? = nil
    ) -> CalendarSlotRecommendation {
        let free = findFreeIntervals(
            request: request,
            busyWindows: busyWindows,
            existingBlocks: existingBlocks,
            cutoffDate: cutoffDate
        )
        return selectWalkSlot(from: free, request: request)
    }

    /// Complete non-overlapping day schedule: reserves the gym recommendation before placing the walk.
    public func planDay(
        request: CalendarPlanRequest,
        busyWindows: [CalendarBusyWindow],
        existingBlocks: [PlannedActivityBlock] = [],
        cutoffDate: Date? = nil
    ) -> CalendarDayPlanResult {
        let free = findFreeIntervals(
            request: request,
            busyWindows: busyWindows,
            existingBlocks: existingBlocks,
            cutoffDate: cutoffDate
        )
        let gym = selectGymSlot(from: free, request: request)
        var reserved = existingBlocks
        if let gymBlock = gym.block {
            reserved.append(gymBlock)
        }
        let walkFree = findFreeIntervals(
            request: request,
            busyWindows: busyWindows,
            existingBlocks: reserved,
            cutoffDate: cutoffDate
        )
        let walk = selectWalkSlot(from: walkFree, request: request)
        return CalendarDayPlanResult(gymRecommendation: gym, walkRecommendation: walk, freeIntervals: free)
    }

    private func mergeIntervals(_ intervals: [CalendarTimeInterval]) -> [CalendarTimeInterval] {
        guard !intervals.isEmpty else { return [] }
        let sorted = intervals.sorted { $0.startDate.compare($1.startDate) == .orderedAscending }
        var merged: [CalendarTimeInterval] = []
        for interval in sorted {
            guard let last = merged.last else {
                merged.append(interval)
                continue
            }
            if last.endDate >= interval.startDate {
                merged[merged.count - 1] = CalendarTimeInterval(
                    validatedStartDate: last.startDate,
                    validatedEndDate: max(last.endDate, interval.endDate)
                )
            } else {
                merged.append(interval)
            }
        }
        return merged
    }

    private func safeBufferMinutes(_ bufferMinutes: Int) -> Int {
        min(max(CalendarPlanRequest.minBufferMinutes, bufferMinutes), CalendarPlanRequest.maxBufferMinutes)
    }
}
