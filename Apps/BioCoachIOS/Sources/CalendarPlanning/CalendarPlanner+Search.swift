import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func clearSuggestion() {
        searchID = nil
        suggestion = nil
    }

    func find(start: Date, end: Date, duration: TimeInterval) async {
        clearSuggestion()
        guard end > start else {
            message = "End time must be after start time."
            return
        }
        let id = UUID()
        searchID = id
        do {
            let busy = selected.isEmpty ? [] : try await source.fetchBusyWindows(
                calendarIds: selected,
                startDate: start,
                endDate: end
            )
            guard searchID == id else { return }
            let occupied = busy.map { DateInterval(start: $0.startDate, end: $0.endDate) }
                + plans.map { DateInterval(start: $0.startDate, end: $0.endDate) }
            let window = DateInterval(start: start, end: end)
            let preferenceStart = try await preferredStart(in: window)
            suggestion = CalendarSlotFinder().find(
                in: window,
                busy: occupied,
                duration: duration,
                buffer: 600,
                preferredStart: preferenceStart
            )
            message = suggestion == nil
                ? "No 15-minute window fits. Try another time."
                : "Review the suggested time before saving."
        } catch {
            guard searchID == id else { return }
            message = "Could not read selected calendars. Deselect them to plan manually."
        }
    }

    func resetCalendars(message: String) {
        calendars = []
        selected = []
        targetCalendarId = nil
        pendingDeletionConfirmation = nil
        self.message = message
    }

    func reconcileSelections() {
        selected.formIntersection(Set(calendars.map(\.id)))
        let writableIDs = Set(writableCalendars.map(\.id))
        if let existing = targetCalendarId, !writableIDs.contains(existing) {
            targetCalendarId = nil
        }
    }
}
