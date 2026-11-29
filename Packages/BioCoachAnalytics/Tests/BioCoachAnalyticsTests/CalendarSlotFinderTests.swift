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

@Test func calendarSlotAtWindowEndIsRejected() {
    let start = Date(timeIntervalSince1970: 0)
    let window = DateInterval(start: start, duration: 3600)
    let busy = [DateInterval(start: start, duration: 3600)]
    #expect(CalendarSlotFinder().find(in: window, busy: busy, duration: 900, buffer: 0) == nil)
}

@Test func calendarSlotExactlyFillsWindowIsAccepted() {
    let start = Date(timeIntervalSince1970: 0)
    let window = DateInterval(start: start, duration: 3600)
    let exact = CalendarSlotFinder().find(in: window, busy: [], duration: 3600, buffer: 0)
    #expect(exact == window)
}
