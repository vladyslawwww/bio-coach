import Foundation

/// Accessibility identifiers synced with `specs/feature-map.json`.
enum AccessibilityID {
    // Day
    static let dayStatusBanner = "biocoach.day.statusBanner"
    static let bannerRetry = "biocoach.banner.retry"
    static let dayListToggle = "biocoach.day.listToggle"
    static let dayEverything = "biocoach.day.everything"
    static let dayThread = "biocoach.day.thread"
    static let dayHeadline = "biocoach.day.headline"
    static let dayPrimaryAction = "biocoach.day.primaryAction"
    static let dayTrainInstead = "biocoach.day.trainInstead"
    static let dayAsk = "biocoach.day.ask"
    static let dayToDoItem = "biocoach.day.toDoItem"
    static let dayEditList = "biocoach.day.editList"
    static let dayPastDays = "biocoach.day.pastDays"
    static let routineSettingsDone = "biocoach.routine.settingsDone"

    // One thread, its past days and the full list
    static let strandAction = "biocoach.strand.action"
    static let strandSources = "biocoach.strand.sources"
    static let strandHistory = "biocoach.strand.history"
    static let strandAsk = "biocoach.strand.ask"
    static let everythingList = "biocoach.everything.list"
    static let pastDaysPreviousMonth = "biocoach.pastDays.previousMonth"
    static let pastDaysNextMonth = "biocoach.pastDays.nextMonth"

    // Body numbers
    static let numbersReading = "biocoach.numbers.reading"
    static let numbersStatusBanner = "biocoach.numbers.statusBanner"
    static let numbersCharts = "biocoach.numbers.charts"

    // Training
    static let trainPrevDay = "biocoach.train.prevDay"
    static let trainDatePicker = "biocoach.train.datePicker"
    static let trainNextDay = "biocoach.train.nextDay"
    static let trainRoutinesButton = "biocoach.train.routinesButton"
    static let trainAnalyticsButton = "biocoach.train.analyticsButton"
    static let trainAddExerciseButton = "biocoach.train.addExerciseButton"
    static let trainMoreMenu = "biocoach.train.moreMenu"
    static let trainEmptyState = "biocoach.train.emptyState"
    static let trainEmptyAddButton = "biocoach.train.emptyAddButton"
    static let trainEmptyRoutinesButton = "biocoach.train.emptyRoutinesButton"
    static let exerciseSaveSet = "biocoach.exercise.saveSet"
    static let trainStatusBanner = "biocoach.train.statusBanner"

    // Coach
    static let coachThreadsButton = "biocoach.coach.threadsButton"
    static let coachNewChatButton = "biocoach.coach.newChatButton"
    static let coachSettingsButton = "biocoach.coach.settingsButton"
    static let coachMoreMenu = "biocoach.coach.moreMenu"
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

    // settings
    static let settingsDoneButton = "biocoach.settings.doneButton"
    static let settingsAppearance = "biocoach.settings.appearance"
    static let settingsSensorySafeMode = "biocoach.settings.sensorySafeMode"

    // 3D Historical Analytics Studio
    static let analytics3DViewport = "biocoach.analytics.viewport3D"
    static let analyticsDoneButton = "biocoach.analytics.doneButton"
}
