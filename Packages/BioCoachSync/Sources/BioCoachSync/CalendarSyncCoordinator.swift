import BioCoachDomain
public import Foundation

/// Production consumer managing calendar permissions, multi-calendar selection, busy fetching, and retry.
public actor CalendarSyncCoordinator {
    private let dataSource: any CalendarDataSourceProtocol
    private var state: CalendarSyncState
    private var hasCustomizedSelection = false
    private var requestGeneration: UInt64 = 0

    public init(dataSource: any CalendarDataSourceProtocol) {
        self.dataSource = dataSource
        state = CalendarSyncState()
    }

    public func currentState() -> CalendarSyncState {
        state
    }

    /// Refreshes permission state, calendar list, and busy windows for the selected calendars.
    public func refresh(startDate: Date, endDate: Date) async -> CalendarSyncState {
        let generation = nextGeneration()
        let permission = await dataSource.permissionStatus()
        guard isCurrent(generation) else { return state }
        switch permission {
        case .notDetermined:
            return commit(
                CalendarSyncState(
                    phase: .needsPermission,
                    availableCalendars: state.availableCalendars,
                    selectedCalendarIds: state.selectedCalendarIds,
                    busyWindows: []
                )
            )
        case .denied:
            return commit(
                CalendarSyncState(
                    phase: .denied,
                    availableCalendars: state.availableCalendars,
                    selectedCalendarIds: state.selectedCalendarIds,
                    busyWindows: []
                )
            )
        case .restricted:
            return commit(
                CalendarSyncState(
                    phase: .restricted,
                    availableCalendars: state.availableCalendars,
                    selectedCalendarIds: state.selectedCalendarIds,
                    busyWindows: []
                )
            )
        case .authorized:
            return await loadAuthorizedState(startDate: startDate, endDate: endDate, generation: generation)
        }
    }

    /// Requests explicit calendar access and loads calendars and busy windows if granted.
    public func requestAccessAndLoad(startDate: Date, endDate: Date) async -> CalendarSyncState {
        let generation = nextGeneration()
        do {
            let granted = try await dataSource.requestAccess()
            guard isCurrent(generation) else { return state }
            if !granted {
                let status = await dataSource.permissionStatus()
                guard isCurrent(generation) else { return state }
                let phase: CalendarSyncPhase = status == .restricted ? .restricted : .denied
                return commit(CalendarSyncState(phase: phase))
            }
            return await loadAuthorizedState(startDate: startDate, endDate: endDate, generation: generation)
        } catch {
            return commitErrorIfCurrent(error, selection: state.selectedCalendarIds, generation: generation)
        }
    }

    /// Toggles selection of one calendar synchronously before refetching busy windows for the range.
    public func toggleCalendar(id: String, startDate: Date, endDate: Date) async -> CalendarSyncState {
        let validIds = Set(state.availableCalendars.map(\.id))
        guard validIds.contains(id) else { return state }
        hasCustomizedSelection = true
        var updatedSelection = state.selectedCalendarIds
        if updatedSelection.contains(id) {
            updatedSelection.remove(id)
        } else {
            updatedSelection.insert(id)
        }
        return await commitSelectionAndFetch(updatedSelection, startDate: startDate, endDate: endDate)
    }

    /// Sets the exact set of selected calendars synchronously and reloads busy windows.
    public func setSelectedCalendars(
        _ calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) async -> CalendarSyncState {
        hasCustomizedSelection = true
        let validIds = Set(state.availableCalendars.map(\.id))
        return await commitSelectionAndFetch(
            calendarIds.intersection(validIds),
            startDate: startDate,
            endDate: endDate
        )
    }

    /// Retries calendar sync after an error or refreshes the current permission state.
    public func retry(startDate: Date, endDate: Date) async -> CalendarSyncState {
        let permission = await dataSource.permissionStatus()
        if permission == .notDetermined {
            return await requestAccessAndLoad(startDate: startDate, endDate: endDate)
        }
        return await refresh(startDate: startDate, endDate: endDate)
    }

    private func nextGeneration() -> UInt64 {
        requestGeneration &+= 1
        return requestGeneration
    }

    private func isCurrent(_ generation: UInt64) -> Bool {
        generation == requestGeneration
    }

    private func commit(_ nextState: CalendarSyncState) -> CalendarSyncState {
        state = nextState
        return state
    }

    private func commitErrorIfCurrent(
        _ error: any Error,
        selection: Set<String>,
        generation: UInt64
    ) -> CalendarSyncState {
        guard isCurrent(generation) else { return state }
        return commit(
            CalendarSyncState(
                phase: .error(error.localizedDescription),
                availableCalendars: state.availableCalendars,
                selectedCalendarIds: selection,
                busyWindows: []
            )
        )
    }

    private func commitSelectionAndFetch(
        _ selection: Set<String>,
        startDate: Date,
        endDate: Date
    ) async -> CalendarSyncState {
        state = CalendarSyncState(
            phase: state.phase,
            availableCalendars: state.availableCalendars,
            selectedCalendarIds: selection,
            busyWindows: state.busyWindows
        )
        let generation = nextGeneration()
        return await fetchWindowsForSelection(
            selection,
            startDate: startDate,
            endDate: endDate,
            generation: generation
        )
    }

    private func loadAuthorizedState(
        startDate: Date,
        endDate: Date,
        generation: UInt64
    ) async -> CalendarSyncState {
        do {
            let calendars = try await dataSource.fetchCalendars()
            guard isCurrent(generation) else { return state }
            guard !calendars.isEmpty else {
                return commit(CalendarSyncState(phase: .emptyCalendars))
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
            return await fetchWindowsForSelection(
                selection,
                startDate: startDate,
                endDate: endDate,
                generation: generation
            )
        } catch {
            return commitErrorIfCurrent(error, selection: state.selectedCalendarIds, generation: generation)
        }
    }

    private func fetchWindowsForSelection(
        _ selection: Set<String>,
        startDate: Date,
        endDate: Date,
        generation: UInt64
    ) async -> CalendarSyncState {
        do {
            let windows = try await dataSource.fetchBusyWindows(
                calendarIds: selection,
                startDate: startDate,
                endDate: endDate
            )
            guard isCurrent(generation) else { return state }
            return commit(
                CalendarSyncState(
                    phase: .ready,
                    availableCalendars: state.availableCalendars,
                    selectedCalendarIds: selection,
                    busyWindows: windows
                )
            )
        } catch {
            return commitErrorIfCurrent(error, selection: selection, generation: generation)
        }
    }
}
