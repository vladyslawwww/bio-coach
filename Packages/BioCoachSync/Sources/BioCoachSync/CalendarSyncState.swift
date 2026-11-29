public import BioCoachDomain

/// Current synchronization and permission phase for external calendars.
public enum CalendarSyncPhase: Equatable, Sendable {
    case needsPermission
    case denied
    case restricted
    case emptyCalendars
    case ready
    case error(String)
}

/// Snapshot of calendar permission, picker selection, and fetched busy windows.
public struct CalendarSyncState: Equatable, Sendable {
    public let phase: CalendarSyncPhase
    public let availableCalendars: [CalendarSourceInfo]
    public let selectedCalendarIds: Set<String>
    public let busyWindows: [CalendarBusyWindow]

    public init(
        phase: CalendarSyncPhase = .needsPermission,
        availableCalendars: [CalendarSourceInfo] = [],
        selectedCalendarIds: Set<String> = [],
        busyWindows: [CalendarBusyWindow] = []
    ) {
        self.phase = phase
        self.availableCalendars = availableCalendars
        self.selectedCalendarIds = selectedCalendarIds
        self.busyWindows = busyWindows
    }
}
