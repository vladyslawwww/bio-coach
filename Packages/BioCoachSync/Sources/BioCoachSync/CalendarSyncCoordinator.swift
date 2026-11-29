public import BioCoachDomain
public import Foundation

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

/// Production consumer managing calendar permissions, multi-calendar selection, busy fetching, and retry.
public actor CalendarSyncCoordinator {
    private let dataSource: any CalendarDataSourceProtocol
    private var state: CalendarSyncState
    private var hasCustomizedSelection = false

    public init(dataSource: any CalendarDataSourceProtocol) {
        self.dataSource = dataSource
        state = CalendarSyncState()
    }

    public func currentState() -> CalendarSyncState {
        state
    }

    /// Refreshes permission state, calendar list, and busy windows for the selected calendars.
    public func refresh(startDate: Date, endDate: Date) async -> CalendarSyncState {
        let permission = await dataSource.permissionStatus()
        switch permission {
        case .notDetermined:
            state = CalendarSyncState(phase: .needsPermission)
            return state
        case .denied:
            state = CalendarSyncState(phase: .denied)
            return state
        case .restricted:
            state = CalendarSyncState(phase: .restricted)
            return state
        case .authorized:
            return await loadAuthorizedState(startDate: startDate, endDate: endDate)
        }
    }

    /// Requests explicit calendar access and loads calendars and busy windows if granted.
    public func requestAccessAndLoad(startDate: Date, endDate: Date) async -> CalendarSyncState {
        do {
            let granted = try await dataSource.requestAccess()
            if !granted {
                let status = await dataSource.permissionStatus()
                let phase: CalendarSyncPhase = status == .restricted ? .restricted : .denied
                state = CalendarSyncState(phase: phase)
                return state
            }
            return await loadAuthorizedState(startDate: startDate, endDate: endDate)
        } catch {
            state = CalendarSyncState(
                phase: .error(error.localizedDescription),
                availableCalendars: state.availableCalendars,
                selectedCalendarIds: state.selectedCalendarIds,
                busyWindows: []
            )
            return state
        }
    }

    /// Toggles selection of one calendar and recomputes busy windows for the active range.
    public func toggleCalendar(id: String, startDate: Date, endDate: Date) async -> CalendarSyncState {
        let validIds = Set(state.availableCalendars.map(\.id))
        guard validIds.contains(id) else {
            return state
        }
        hasCustomizedSelection = true
        var updatedSelection = state.selectedCalendarIds
        if updatedSelection.contains(id) {
            updatedSelection.remove(id)
        } else {
            updatedSelection.insert(id)
        }
        return await fetchWindowsForSelection(updatedSelection, startDate: startDate, endDate: endDate)
    }

    /// Sets the exact set of selected calendars and reloads busy windows.
    public func setSelectedCalendars(
        _ calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) async -> CalendarSyncState {
        hasCustomizedSelection = true
        let validIds = Set(state.availableCalendars.map(\.id))
        let clamped = calendarIds.intersection(validIds)
        return await fetchWindowsForSelection(clamped, startDate: startDate, endDate: endDate)
    }

    /// Retries calendar sync after an error or refreshes the current permission state.
    public func retry(startDate: Date, endDate: Date) async -> CalendarSyncState {
        let permission = await dataSource.permissionStatus()
        if permission == .notDetermined {
            return await requestAccessAndLoad(startDate: startDate, endDate: endDate)
        }
        return await refresh(startDate: startDate, endDate: endDate)
    }

    private func loadAuthorizedState(startDate: Date, endDate: Date) async -> CalendarSyncState {
        do {
            let calendars = try await dataSource.fetchCalendars()
            guard !calendars.isEmpty else {
                state = CalendarSyncState(phase: .emptyCalendars)
                return state
            }
            let availableIds = Set(calendars.map(\.id))
            let selection: Set<String> = hasCustomizedSelection
                ? state.selectedCalendarIds.intersection(availableIds)
                : availableIds
            state = CalendarSyncState(
                phase: .ready,
                availableCalendars: calendars,
                selectedCalendarIds: selection,
                busyWindows: []
            )
            return await fetchWindowsForSelection(selection, startDate: startDate, endDate: endDate)
        } catch {
            state = CalendarSyncState(
                phase: .error(error.localizedDescription),
                availableCalendars: state.availableCalendars,
                selectedCalendarIds: state.selectedCalendarIds,
                busyWindows: []
            )
            return state
        }
    }

    private func fetchWindowsForSelection(
        _ selection: Set<String>,
        startDate: Date,
        endDate: Date
    ) async -> CalendarSyncState {
        do {
            let windows = try await dataSource.fetchBusyWindows(
                calendarIds: selection,
                startDate: startDate,
                endDate: endDate
            )
            state = CalendarSyncState(
                phase: .ready,
                availableCalendars: state.availableCalendars,
                selectedCalendarIds: selection,
                busyWindows: windows
            )
            return state
        } catch {
            state = CalendarSyncState(
                phase: .error(error.localizedDescription),
                availableCalendars: state.availableCalendars,
                selectedCalendarIds: selection,
                busyWindows: []
            )
            return state
        }
    }
}
