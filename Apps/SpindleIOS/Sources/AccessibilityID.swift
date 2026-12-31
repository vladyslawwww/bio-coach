import Foundation

/// Accessibility identifiers synced with `specs/feature-map.json`.
enum AccessibilityID {
    // Day
    static let dayStatusBanner = "spindle.day.statusBanner"
    static let bannerRetry = "spindle.banner.retry"
    static let dayListToggle = "spindle.day.listToggle"
    static let dayEverything = "spindle.day.everything"
    static let dayThread = "spindle.day.thread"
    static let dayHeadline = "spindle.day.headline"
    static let dayPrimaryAction = "spindle.day.primaryAction"
    static let dayTrainInstead = "spindle.day.trainInstead"
    static let dayAsk = "spindle.day.ask"
    static let dayToDoItem = "spindle.day.toDoItem"
    static let dayEditList = "spindle.day.editList"
    static let dayPastDays = "spindle.day.pastDays"
    static let routineSettingsDone = "spindle.routine.settingsDone"

    // One thread, its past days and the full list
    static let strandAction = "spindle.strand.action"
    static let strandSources = "spindle.strand.sources"
    static let strandHistory = "spindle.strand.history"
    static let strandAsk = "spindle.strand.ask"
    static let everythingList = "spindle.everything.list"
    static let pastDaysPreviousMonth = "spindle.pastDays.previousMonth"
    static let pastDaysNextMonth = "spindle.pastDays.nextMonth"

    // Body numbers
    static let numbersReading = "spindle.numbers.reading"
    static let numbersStatusBanner = "spindle.numbers.statusBanner"
    static let numbersCharts = "spindle.numbers.charts"

    // Training
    static let trainPrevDay = "spindle.train.prevDay"
    static let trainDatePicker = "spindle.train.datePicker"
    static let trainNextDay = "spindle.train.nextDay"
    static let trainRoutinesButton = "spindle.train.routinesButton"
    static let trainAnalyticsButton = "spindle.train.analyticsButton"
    static let trainAddExerciseButton = "spindle.train.addExerciseButton"
    static let trainMoreMenu = "spindle.train.moreMenu"
    static let trainEmptyState = "spindle.train.emptyState"
    static let trainEmptyAddButton = "spindle.train.emptyAddButton"
    static let trainEmptyRoutinesButton = "spindle.train.emptyRoutinesButton"
    static let exerciseSaveSet = "spindle.exercise.saveSet"
    static let trainStatusBanner = "spindle.train.statusBanner"

    // Coach
    static let coachThreadsButton = "spindle.coach.threadsButton"
    static let coachNewChatButton = "spindle.coach.newChatButton"
    static let coachSettingsButton = "spindle.coach.settingsButton"
    static let coachMoreMenu = "spindle.coach.moreMenu"
    static let coachEmptyTitle = "spindle.coach.emptyTitle"
    static let coachAddKeyButton = "spindle.coach.addKeyButton"
    static let coachInputField = "spindle.coach.inputField"
    static let coachVoiceButton = "spindle.coach.voiceButton"
    static let coachVoiceEnginePicker = "spindle.coach.voiceEnginePicker"
    static let coachVoicePacksLink = "spindle.coach.voicePacksLink"
    static let coachSendButton = "spindle.coach.sendButton"
    static let coachPauseReply = "spindle.coach.pauseReply"
    static let coachResumeReply = "spindle.coach.resumeReply"
    static let coachKeepPartialReply = "spindle.coach.keepPartialReply"
    static let coachBranchHere = "spindle.coach.branchHere"
    static let coachReplayPrompt = "spindle.coach.replayPrompt"
    static let coachAPIKeyField = "spindle.coach.apiKeyField"
    static let coachSaveKeyButton = "spindle.coach.saveKeyButton"
    static let coachSettingsDoneButton = "spindle.coach.settingsDoneButton"

    // settings
    static let settingsDoneButton = "spindle.settings.doneButton"
    static let settingsAppearance = "spindle.settings.appearance"
    static let settingsSensorySafeMode = "spindle.settings.sensorySafeMode"

    // 3D Historical Analytics Studio
    static let analytics3DViewport = "spindle.analytics.viewport3D"
    static let analyticsDoneButton = "spindle.analytics.doneButton"
}
