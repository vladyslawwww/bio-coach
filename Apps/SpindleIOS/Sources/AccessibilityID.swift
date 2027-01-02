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
    static let strandGoal = "spindle.strand.goal"
    static let strandExplanation = "spindle.strand.explanation"
    static let strandQuestion = "spindle.strand.question"
    static let strandAskMeaning = "spindle.strand.askMeaning"
    static let everythingList = "spindle.everything.list"
    static let pastDaysPreviousMonth = "spindle.pastDays.previousMonth"
    static let pastDaysNextMonth = "spindle.pastDays.nextMonth"

    // Goals
    static let goalMeasure = "spindle.goals.measure"
    static let goalTarget = "spindle.goals.target"
    static let goalPace = "spindle.goals.pace"
    static let goalStepper = "spindle.goals.stepper"
    static let goalSave = "spindle.goals.save"
    static let goalUndo = "spindle.goals.undo"
    static let suggestionTry = "spindle.suggestions.try"
    static let suggestionRefuse = "spindle.suggestions.refuse"
    static let suggestionUndo = "spindle.suggestions.undo"
    static let suggestionUndoAll = "spindle.suggestions.undoAll"

    // Milestones
    static let milestonesHeadline = "spindle.milestones.headline"
    static let milestonesItem = "spindle.milestones.item"
    static let milestonesReached = "spindle.milestones.reached"
    static let milestonesAsk = "spindle.milestones.ask"

    // Recaps
    static let recapsPicker = "spindle.recaps.picker"
    static let recapsHeadline = "spindle.recaps.headline"
    static let recapsBack = "spindle.recaps.back"
    static let recapsNext = "spindle.recaps.next"
    static let recapsAsk = "spindle.recaps.ask"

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
    static let trainVoiceButton = "spindle.train.voiceButton"
    static let trainMoreMenu = "spindle.train.moreMenu"
    static let trainEmptyState = "spindle.train.emptyState"
    static let trainEmptyAddButton = "spindle.train.emptyAddButton"
    static let trainEmptyRoutinesButton = "spindle.train.emptyRoutinesButton"
    static let exerciseVoiceButton = "spindle.exercise.voiceButton"
    static let exerciseSaveSet = "spindle.exercise.saveSet"
    static let trainStatusBanner = "spindle.train.statusBanner"
    static let trainGymsButton = "spindle.train.gymsButton"
    static let gymsDone = "spindle.gyms.done"
    static let gymAddMachine = "spindle.gyms.addMachine"
    static let machineName = "spindle.machine.name"
    static let machineSave = "spindle.machine.save"
    static let machineCancel = "spindle.machine.cancel"
    static let labelScan = "spindle.label.scan"
    static let labelScanResult = "spindle.label.result"

    // Clew
    static let clewThreadsButton = "spindle.clew.threadsButton"
    static let clewNewChatButton = "spindle.clew.newChatButton"
    static let clewSettingsButton = "spindle.clew.settingsButton"
    static let clewMoreMenu = "spindle.clew.moreMenu"
    static let clewEmptyTitle = "spindle.clew.emptyTitle"
    static let clewHidePattern = "spindle.clew.hidePattern"
    static let clewAddKeyButton = "spindle.clew.addKeyButton"
    static let clewInputField = "spindle.clew.inputField"
    static let clewVoiceButton = "spindle.clew.voiceButton"
    static let clewVoiceEnginePicker = "spindle.clew.voiceEnginePicker"
    static let clewVoicePacksLink = "spindle.clew.voicePacksLink"
    static let clewSendButton = "spindle.clew.sendButton"
    static let clewPauseReply = "spindle.clew.pauseReply"
    static let clewResumeReply = "spindle.clew.resumeReply"
    static let clewKeepPartialReply = "spindle.clew.keepPartialReply"
    static let clewBranchHere = "spindle.clew.branchHere"
    static let clewReplayPrompt = "spindle.clew.replayPrompt"
    static let clewAPIKeyField = "spindle.clew.apiKeyField"
    static let clewSaveKeyButton = "spindle.clew.saveKeyButton"
    static let clewSettingsDoneButton = "spindle.clew.settingsDoneButton"

    // settings
    static let settingsDoneButton = "spindle.settings.doneButton"
    static let settingsAppearance = "spindle.settings.appearance"
    static let settingsSensorySafeMode = "spindle.settings.sensorySafeMode"

    // 3D Historical Analytics Studio
    static let analytics3DViewport = "spindle.analytics.viewport3D"
    static let analyticsDoneButton = "spindle.analytics.doneButton"
}
