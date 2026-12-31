import Foundation

/// Accessibility identifiers synced with `specs/feature-map.json` for the 4-tab ADR-0012 app.
enum AccessibilityID {
    // Today tab (Routines, Streaks & Pillar Goal Calendar)
    static let todayStatusBanner = "biocoach.today.statusBanner"
    static let todaySlotPicker = "biocoach.today.slotPicker"
    static let todayRoutineSettingsButton = "biocoach.today.routineSettingsButton"
    static let todayMilestonesButton = "biocoach.today.milestonesButton"
    static let todayAnalyticsButton = "biocoach.today.analyticsButton"
    static let todayPrimaryRoutineAction = "biocoach.today.primaryRoutineAction"
    static let todayStreakCard = "biocoach.today.streakCard"
    static let todayCalendarModeToggle = "biocoach.today.calendarModeToggle"
    static let todayCalendarPrevMonth = "biocoach.today.calendarPrevMonth"
    static let todayCalendarNextMonth = "biocoach.today.calendarNextMonth"
    static let todayRoutineSettingsDone = "biocoach.today.routineSettingsDone"

    // Train tab (FitNotes)
    static let trainPrevDay = "biocoach.train.prevDay"
    static let trainDatePicker = "biocoach.train.datePicker"
    static let trainNextDay = "biocoach.train.nextDay"
    static let trainRoutinesButton = "biocoach.train.routinesButton"
    static let trainAnalyticsButton = "biocoach.train.analyticsButton"
    static let trainAddExerciseButton = "biocoach.train.addExerciseButton"
    static let trainEmptyState = "biocoach.train.emptyState"
    static let trainEmptyAddButton = "biocoach.train.emptyAddButton"
    static let trainEmptyRoutinesButton = "biocoach.train.emptyRoutinesButton"
    static let trainStatusBanner = "biocoach.train.statusBanner"

    // Coach tab (BYOK-only AI Harness)
    static let coachThreadsButton = "biocoach.coach.threadsButton"
    static let coachNewChatButton = "biocoach.coach.newChatButton"
    static let coachSettingsButton = "biocoach.coach.settingsButton"
    static let coachEmptyTitle = "biocoach.coach.emptyTitle"
    static let coachAddKeyButton = "biocoach.coach.addKeyButton"
    static let coachInputField = "biocoach.coach.inputField"
    static let coachVoiceButton = "biocoach.coach.voiceButton"
    static let coachVoiceEnginePicker = "biocoach.coach.voiceEnginePicker"
    static let coachVoicePacksLink = "biocoach.coach.voicePacksLink"
    static let coachSendButton = "biocoach.coach.sendButton"
    static let coachPauseReply = "biocoach.coach.pauseReply"
    static let coachResumeReply = "biocoach.coach.resumeReply"
    static let coachKeepPartialReply = "biocoach.coach.keepPartialReply"
    static let coachBranchHere = "biocoach.coach.branchHere"
    static let coachReplayPrompt = "biocoach.coach.replayPrompt"
    static let coachAPIKeyField = "biocoach.coach.apiKeyField"
    static let coachSaveKeyButton = "biocoach.coach.saveKeyButton"
    static let coachSettingsDoneButton = "biocoach.coach.settingsDoneButton"

    // Health tab (Minimal glance + 1-tap check-in + focused sheets)
    static let healthSettingsButton = "biocoach.health.settingsButton"
    static let healthAnalyticsButton = "biocoach.health.analyticsButton"
    static let healthStatusBanner = "biocoach.health.statusBanner"
    static let healthStepsTile = "biocoach.health.stepsTile"
    static let healthWeightTile = "biocoach.health.weightTile"
    static let healthWaterQuickLog = "biocoach.health.waterQuickLog"
    static let healthSupplementQuickLog = "biocoach.health.supplementQuickLog"
    static let healthCaffeineCard = "biocoach.health.caffeineCard"
    static let healthSettingsDoneButton = "biocoach.health.settingsDoneButton"
    static let settingsSensorySafeMode = "biocoach.settings.sensorySafeMode"

    // 3D Historical Analytics Studio
    static let analytics3DViewport = "biocoach.analytics.viewport3D"
    static let analyticsDoneButton = "biocoach.analytics.doneButton"
}
