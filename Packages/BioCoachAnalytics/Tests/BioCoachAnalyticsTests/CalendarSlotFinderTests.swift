import BioCoachAnalytics
import Foundation
import Testing

@Test func calendarSlotsRespectOverlapsAndBuffers() {
    let start = Date(timeIntervalSince1970: 0)
    let window = DateInterval(start: start, duration: 4 * 3600)
    let busy = [
        DateInterval(start: start.addingTimeInterval(1800), duration: 3600),
        DateInterval(start: start.addingTimeInterval(3000), duration: 3600),
    ]
    let slot = CalendarSlotFinder().find(in: window, busy: busy, duration: 3600, buffer: 300)
    #expect(slot?.start == start.addingTimeInterval(6900))
}

@Test func calendarSlotsFallBackOrReturnNil() {
    let start = Date(timeIntervalSince1970: 0)
    let finder = CalendarSlotFinder()
    let short = DateInterval(start: start, duration: 1200)
    #expect(finder.find(in: short, busy: [], duration: 3600, buffer: 0)?.duration == 900)
    let blocked = [DateInterval(start: start, duration: 600)]
    #expect(finder.find(in: short, busy: blocked, duration: 3600, buffer: 0) == nil)
}

@Test func calendarSlotsFitExactlyBetweenBufferAndWindowEnd() {
    let start = Date(timeIntervalSince1970: 0)
    let window = DateInterval(start: start, duration: 1800)
    let finder = CalendarSlotFinder()
    let exact = finder.find(in: window, busy: [], duration: 1800, buffer: 0)
    #expect(exact == window)

    let busy = [DateInterval(start: start + 1200, duration: 600)]
    let buffered = finder.find(in: window, busy: busy, duration: 900, buffer: 300)
    #expect(buffered == DateInterval(start: start, duration: 900))
}

@Test("AC-1: A workday movement plan places a walk and a separate standing break around meetings")
func workdayMovementBreaksUseFreeWorkHours() {
    let start = Date(timeIntervalSince1970: 1_760_000_000)
    let workHours = DateInterval(start: start, duration: 8 * 3600)
    let meeting = DateInterval(start: start, duration: 3600)

    let breaks = MovementBreakScheduler().schedule(
        in: workHours,
        busy: [meeting],
        walkDuration: 900,
        standingDuration: 300,
        buffer: 600
    )

    #expect(breaks?.walk == DateInterval(start: start + 4200, duration: 900))
    #expect(breaks?.standing == DateInterval(start: start + 5700, duration: 300))
}

@Test("AC-1: A movement break is not suggested outside work hours or over a meeting")
func workdayMovementBreaksRequireTwoFreeSlots() {
    let start = Date(timeIntervalSince1970: 1_760_000_000)
    let workHours = DateInterval(start: start, duration: 900)
    let meeting = DateInterval(start: start, duration: 900)

    let breaks = MovementBreakScheduler().schedule(
        in: workHours,
        busy: [meeting],
        walkDuration: 900,
        standingDuration: 300,
        buffer: 0
    )

    #expect(breaks == nil)
}

@Test("An inferred start time ranks available slots without extending availability")
func inferredStartRanksAvailableSlot() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
    let day = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30)) ?? .distantPast
    let window = DateInterval(start: day.addingTimeInterval(8 * 3600), duration: 4 * 3600)
    let preferred = day.addingTimeInterval(10 * 3600)
    let finder = CalendarSlotFinder()

    let ranked = finder.find(in: window, busy: [], duration: 1800, buffer: 0, preferredStart: preferred)
    let outside = finder.find(
        in: window,
        busy: [],
        duration: 1800,
        buffer: 0,
        preferredStart: day.addingTimeInterval(7 * 3600)
    )

    #expect(ranked?.start == preferred)
    #expect(outside?.start == window.start)
}
