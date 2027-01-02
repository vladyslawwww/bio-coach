<!-- GENERATED FILE: DO NOT EDIT MANUALLY. Run `./scripts/gen-docs.sh` to update. -->

# Technical architecture and app logic map

This file is generated deterministically from `monorepo.json`, Swift `Sources/`, `specs/formal/SpindleSafety.tla`, `specs/formal/SpindleSafety.cfg`, and `.agents/skills/`. Pre-commit hooks and CI reject any drift.

## 1. Monorepo module dependency DAG

```mermaid
flowchart TD
    subgraph layer_0_test_support["Layer 0: test-support"]
        SpindleTestSupport["SpindleTestSupport (4 symbols)"]
    end
    subgraph layer_1_domain["Layer 1: domain"]
        SpindleDomain["SpindleDomain (133 symbols)"]
    end
    subgraph layer_2_engine["Layer 2: engine"]
        SpindleAnalytics["SpindleAnalytics (61 symbols)"]
        SpindlePersistence["SpindlePersistence (58 symbols)"]
        SpindleSync["SpindleSync (61 symbols)"]
        SpindleVision["SpindleVision (10 symbols)"]
        SpindleVoice["SpindleVoice (13 symbols)"]
    end
    subgraph layer_3_orchestration["Layer 3: orchestration"]
        SpindleClew["SpindleClew (42 symbols)"]
    end
    subgraph layer_4_apps["Layer 4: apps"]
        SpindleBrand["SpindleBrand (0 symbols)"]
        SpindleGlance["SpindleGlance (0 symbols)"]
        SpindleIOS["SpindleIOS (1 symbol)"]
        SpindleWatch["SpindleWatch (1 symbol)"]
    end
    SpindleAnalytics --> SpindleDomain
    SpindleClew --> SpindleAnalytics
    SpindleClew --> SpindleDomain
    SpindleGlance --> SpindleDomain
    SpindleIOS --> SpindleAnalytics
    SpindleIOS --> SpindleClew
    SpindleIOS --> SpindleDomain
    SpindleIOS --> SpindlePersistence
    SpindleIOS --> SpindleSync
    SpindleIOS --> SpindleVision
    SpindleIOS --> SpindleVoice
    SpindlePersistence --> SpindleDomain
    SpindleSync --> SpindleDomain
    SpindleWatch --> SpindleDomain
    SpindleWatch --> SpindleSync
```

## 2. Source import edges and planned platform inputs

Solid arrows (`imports`) are derived directly from Swift `import` declarations in `Sources/` (compile-time module dependencies, not runtime call chains). Dashed arrows (`planned`) mark external platform adapters not yet wired in source.

```mermaid
flowchart LR
    subgraph planned_inputs["Planned external platform inputs"]
        HK["Apple HealthKit + Fitatu nutrition (planned adapter)"]
        WatchIn["Apple Watch set logging (planned)"]
        Manual["ADHD 2-tap capture (planned)"]
    end

    subgraph core["Implemented Swift 6 packages"]
        SpindleSync["SpindleSync: AppleHealthKitDataSource, CalendarDataSourceProtocol, CalendarEventWriterProtocol, CalendarLinkedEventLookup (+57 more)"]
        SpindlePersistence["SpindlePersistence: ActivityPlanConflict, ActivityPlanRepository, AppBackup, AppBackupError (+54 more)"]
        SpindleDomain["SpindleDomain: AdjustableSettings, BeverageKind, BodyFatTapeMethod, BodyGoal (+129 more)"]
        SpindleAnalytics["SpindleAnalytics: AnalyticsKPI, AnalyticsLens, AnalyticsSeriesPoint, AnalyticsTimeRange (+57 more)"]
        SpindleClew["SpindleClew: BYOKClewError, BYOKConnectionCheckResult, BYOKHarnessAgent, BYOKHarnessConfig (+38 more)"]
    end

    subgraph surfaces["Native app targets (scaffolded)"]
        SpindleIOS["SpindleIOS: SpindleIOSApp"]
        SpindleWatch["SpindleWatch: SpindleWatchApp"]
    end

    HK -.->|planned| SpindleSync
    WatchIn -.->|planned| SpindleSync
    Manual -.->|planned| SpindlePersistence
    SpindleAnalytics -->|imports| SpindleDomain
    SpindleClew -->|imports| SpindleDomain
    SpindleIOS -->|imports| SpindleAnalytics
    SpindleIOS -->|imports| SpindleClew
    SpindleIOS -->|imports| SpindleDomain
    SpindleIOS -->|imports| SpindlePersistence
    SpindleIOS -->|imports| SpindleSync
    SpindlePersistence -->|imports| SpindleDomain
    SpindleSync -->|imports| SpindleDomain
    SpindleWatch -->|imports| SpindleDomain
    SpindleWatch -->|imports| SpindleSync
```

### Target end-to-end data and logic pipeline (planned runtime wiring)

Dashed arrows below show the runtime flow from platform sources through the Swift packages and on-device storage.

```mermaid
flowchart LR
    Inputs["HealthKit, Fitatu, Watch, 2-Tap Capture (planned)"] -.->|planned| PipeSync["SpindleSync (HealthSnapshotMerger)"]
    PipeSync -.-> PipePersist["SpindlePersistence (on-device stores)"]
    PipePersist -.->|planned| PipeAnalytics["SpindleAnalytics (PillarCalendarEngine + PatternFinder)"]
    PipeAnalytics -.->|planned| PipeClew["SpindleClew (PrivacyRedactor + BYOK)"]
    PipeAnalytics -.->|planned| PipeApps["SpindleIOS / SpindleWatch (scaffolded)"]
    PipeClew -.->|planned| PipeApps
```

## 3. Formal safety state machine (`specs/formal/SpindleSafety.tla`)

Transitions below are parsed directly from active `Next` disjuncts in `specs/formal/SpindleSafety.tla`.

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> active: StartSession
    active --> saved: SaveSession
    active --> idle: EditOrDeleteSession
    saved --> idle: EditOrDeleteSession
```

**Verified formal invariants:** `TypeInvariant`, `NoDuplicateMergedWorkouts`, `PrivacyRedactionBeforeDispatch`

## 4. Live module public API and app entrypoint inventory

| Module | Layer | Internal deps | Public API / App Entrypoint |
| --- | --- | --- | --- |
| `SpindleAnalytics` | `engine` | SpindleDomain | `AnalyticsKPI`, `AnalyticsLens`, `AnalyticsSeriesPoint`, `AnalyticsTimeRange`, `AnatomySnapshot`, `BodyMetricPercentileReference`, `BodyMetricPercentileResult`, `BodyWeightReview`, `CalendarSlotFinder`, `ChartTakeaway`, `CircumferenceBodyFat`, `CompetitionArchive`, `DailyNumber`, `DailyNumbers`, `DailyRoutineEvaluation`, `DailyRoutineEvaluator`, `EvaluatedRoutineItem`, `ExerciseAllTimePRs`, `ExercisePRKind`, `ExerciseProgressAnalytics`, `ExerciseSessionRecord`, `GoalBaseline`, `GoalDraft`, `GoalPlan`, `HistoricalAnalytics3DEngine`, `HistoricalAnalyticsLensReport`, `HypertrophyVolumeEngine`, `MovementBreakSchedule`, `MovementBreakScheduler`, `MuscleVolumeSummary`, `NutritionDailyTargetFlexAllocation`, `NutritionTargetFlexPlanner`, `PatternFinder`, `PersonalRecap`, `PillarCalendarDay`, `PillarCalendarEngine`, `PillarCalendarMonth`, `PillarDayDetail`, `PillarExplanation`, `PillarGoalStatus`, `PillarPart`, `PillarStrand`, `PopulationPercentileBand`, `ProactiveClewEngine`, `ProactiveClewSignal`, `ProactiveSignalKind`, `ProgressMilestones`, `ReferenceAgeBand`, `ReferenceSexCohort`, `RoutineItemStatus`, `ScatterPoint3D`, `SleepWindDownPlanner`, `SpindleBand`, `SpindleDay`, `SpindleDuration`, `SuggestionEngine`, `SurfaceBarPoint`, `TrainingProgressReport`, `VolumeZone`, `WaistMeasurementProtocol`, `WeightTrendPoint` |
| `SpindleBrand` | `apps` | none | none |
| `SpindleClew` | `orchestration` | SpindleDomain, SpindleAnalytics | `BYOKClewError`, `BYOKConnectionCheckResult`, `BYOKHarnessAgent`, `BYOKHarnessConfig`, `BYOKHarnessMessage`, `BYOKHarnessToolExecutorProtocol`, `BYOKHarnessTurnError`, `BYOKHarnessTurnInput`, `BYOKJSONValue`, `BYOKModelDescriptor`, `BYOKPlatform`, `BYOKProviderDiagnostics`, `BYOKReasoningEffort`, `BYOKToolCall`, `BYOKToolDefinition`, `BYOKToolExecutionOutcome`, `BYOKTurnEvent`, `BYOKTurnResponse`, `ClewCalculation`, `ClewChartBar`, `ClewChartReading`, `ClewFood`, `ClewHTTPRequest`, `ClewHTTPResponse`, `ClewHTTPStreamingTransport`, `ClewHTTPTransport`, `ClewReplySegment`, `ClewResearch`, `ExaSearchClient`, `ExerciseDemoCandidate`, `GeminiGroundedSearch`, `KeychainSecretStore`, `PrivacyRedactor`, `PublicSearchQuery`, `PublicWebError`, `PublicWebResponse`, `PublicWebTransport`, `SecretStoreProtocol`, `URLSessionPublicWebTransport`, `URLSessionYouTubeMetadataTransport`, `YouTubeExerciseDemoVerifier`, `YouTubeMetadataHTTPTransport` |
| `SpindleDomain` | `domain` | none | `AdjustableSettings`, `BeverageKind`, `BodyFatTapeMethod`, `BodyGoal`, `BodyMassSample`, `BodyMeasurementKind`, `BodyMeasurementReading`, `CaffeineIntakeLog`, `CaffeinePolicy`, `CaffeineSource`, `CalendarBusyWindow`, `CalendarSourceInfo`, `ClewChatAttachment`, `ClewChatMessage`, `ClewChatRole`, `ClewChatThread`, `ClewHealthRecord`, `ClewMemoryNote`, `ClewQuestion`, `ClewToolActionRecord`, `ConditioningSession`, `CorrelationFinding`, `DailyHealthSnapshot`, `DailyNutrition`, `DailyRoutineArchive`, `DailyRoutineConfig`, `DataSourceKind`, `Daylight`, `DomainValidationError`, `EquipmentKind`, `ExerciseCatalog`, `ExerciseDefinition`, `ExerciseSetLog`, `Food`, `FoodEntry`, `FoodFacts`, `FoodNutrientTotal`, `FoodOrigin`, `FoodPortion`, `FoodSearch`, `FoodTotals`, `FoodUnit`, `GoalSettings`, `GuardedUndo`, `GymExerciseSubstitutions`, `GymMachineAlternativeRanker`, `GymMachineKind`, `GymMachineProfile`, `GymMembershipROI`, `GymSettings`, `HeartMetrics`, `ImportedActivity`, `JointStressTier`, `MeasurementCheckIn`, `MeasurementCheckInSchedule`, `MeasurementCheckInSnapshot`, `MesocycleAutoregulationEngine`, `MesocycleDay`, `MesocycleEngine`, `MesocyclePlan`, `MesocycleSplitTemplate`, `MesocycleWeekAdjustment`, `MoodCheckIn`, `MuscleBiofeedback`, `MuscleGroup`, `NamedExercise`, `NextAction`, `NextStep`, `Nutrient`, `NutritionDailyTarget`, `NutritionField`, `NutritionTargetAgreement`, `PillarGoalThresholds`, `PillarKind`, `PlannedActivityBlock`, `PlannedActivityKind`, `PlannedExerciseSlot`, `PlateCalculator`, `PlateCount`, `PlateLoadout`, `ProgressPhotoReference`, `RankedGymMachineAlternative`, `RecentExercise`, `RecentFood`, `RestTimer`, `RoutineDayOverride`, `RoutineItem`, `RoutineItemKind`, `RoutinePause`, `RoutineSlot`, `SetTechnique`, `SkyLook`, `SleepRecord`, `SleepStageTotals`, `SpindleLink`, `SpokenSet`, `SuggestedSetting`, `Suggestion`, `SuggestionMemory`, `SupplementIntakeLog`, `SupplementProductLabel`, `SupplementSchedule`, `SupplementTimingSlot`, `SurfaceAction`, `TimeBudgetedMVSPlan`, `TimeBudgetedMVSPlanner`, `TodayGlance`, `TrainingCoverageGroup`, `TrainingExerciseCategory`, `TrainingExerciseDefinition`, `TrainingExerciseIdentity`, `TrainingExerciseLibrary`, `TrainingExerciseLoadEntry`, `TrainingExerciseLoadType`, `TrainingProgressionAction`, `TrainingProgressionEngine`, `TrainingRecommendation`, `TrainingRecoveryFeedback`, `TrainingSetDetails`, `TrainingSetTarget`, `TrainingStylePreferences`, `TrainingVenueProfile`, `TripDetector`, `V60Serving`, `VolumeLandmarks`, `WarmupSetTarget`, `WaterIntakeLog`, `WaterRoutine`, `WeeklyReminder`, `WellnessRoutineSnapshot`, `WorkoutRoutine`, `WorkoutRoutineExercise`, `WorkoutSession` |
| `SpindleGlance` | `apps` | SpindleDomain | none |
| `SpindleIOS` | `apps` | SpindleDomain, SpindleAnalytics, SpindleSync, SpindleClew, SpindlePersistence, SpindleVision, SpindleVoice | `SpindleIOSApp` |
| `SpindlePersistence` | `engine` | SpindleDomain | `ActivityPlanConflict`, `ActivityPlanRepository`, `AppBackup`, `AppBackupError`, `AppBackupStore`, `BodyGoalRepository`, `ClewConversationRepositoryProtocol`, `ClewHealthRecordRepository`, `ClewMemoryRepositoryProtocol`, `CompetitionBookmark`, `ConditioningSessionRepository`, `DailyRoutineConfigPatch`, `DailyRoutineRepository`, `DailyRoutineRepositoryProtocol`, `DeletedDirectSetRecord`, `DirectSetInput`, `FileClewConversationRepository`, `FileClewMemoryRepository`, `FileMesocycleRepository`, `FileTrainingStyleRepository`, `FileWorkoutRoutineRepository`, `FileWorkoutSessionRepository`, `FoodImportReceipt`, `FoodLogChange`, `FoodRepository`, `GymSettingsRepository`, `HealthSnapshotEntity`, `HealthSnapshotRepositoryProtocol`, `ImportedHealthSnapshotRepository`, `InMemoryClewConversationRepository`, `InMemoryClewMemoryRepository`, `InMemoryHealthSnapshotRepository`, `InMemoryMesocycleRepository`, `InMemoryTrainingStyleRepository`, `InMemoryWorkoutRoutineRepository`, `InMemoryWorkoutSessionRepository`, `IntakeDraft`, `IntakeDraftStore`, `IntakeDraftStoreError`, `IntakeQuestion`, `LocalProgressPhotoStore`, `MeasurementCheckInRepository`, `MeasurementCheckInStoring`, `MesocycleRepositoryProtocol`, `NutritionGoalRepository`, `RoutineFieldChange`, `RoutineItemPatch`, `RoutineOverrideState`, `SpindleDatabase`, `SuggestionRepository`, `SwiftDataHealthSnapshotRepository`, `TrainingScreenMode`, `TrainingSessionCoordinator`, `TrainingSessionState`, `TrainingStyleRepositoryProtocol`, `WellnessRoutineRepository`, `WorkoutRoutineRepositoryProtocol`, `WorkoutSessionRepositoryProtocol` |
| `SpindleSync` | `engine` | SpindleDomain | `AppleHealthKitDataSource`, `CalendarDataSourceProtocol`, `CalendarEventWriterProtocol`, `CalendarLinkedEventLookup`, `CalendarPermissionStatus`, `CalendarSyncError`, `EventKitCalendarDataSource`, `FakeHealthKitDataSource`, `FileHealthSourceConnectionStore`, `FileWatchPendingStore`, `FitatuExport`, `FitatuExportError`, `FoodLookup`, `FoodLookupError`, `HealthAuthorizationStatus`, `HealthDataSourceProtocol`, `HealthExportReconciler`, `HealthFood`, `HealthKitClewActivityDay`, `HealthKitClewMedication`, `HealthKitClewSample`, `HealthRecordWriting`, `HealthSnapshotMerger`, `HealthSource`, `HealthSourceConnectionState`, `HealthSourceConnectionStoreProtocol`, `HealthSourceSyncPolicy`, `HealthSyncError`, `HealthSyncGeneration`, `HealthWriteRecord`, `InMemoryCalendarDataSource`, `InMemoryHealthSourceConnectionStore`, `InMemoryWatchPendingStore`, `InMemoryWatchSessionSink`, `OpenFoodFactsClient`, `ReferenceFoods`, `WatchAction`, `WatchCaptureError`, `WatchConnectivityReceiver`, `WatchConnectivityTransport`, `WatchDay`, `WatchFlushReport`, `WatchHandoff`, `WatchInbox`, `WatchOutboxEntry`, `WatchOutboxState`, `WatchPendingStoreProtocol`, `WatchReceiveReceipt`, `WatchReceiveStatus`, `WatchSessionDraft`, `WatchSessionEnvelope`, `WatchSessionIngestor`, `WatchSessionOutbox`, `WatchSessionReceiving`, `WatchSessionRecorder`, `WatchSessionSinkProtocol`, `WatchSessionTransportProtocol`, `WatchSetFormState`, `WatchSetInput`, `WatchTransferError`, `WatchTransferOutcome` |
| `SpindleTestSupport` | `test-support` | none | `PropertyFailure`, `SeededGenerator`, `checkProperty`, `shrinkInt` |
| `SpindleVision` | `engine` | none | `BarcodeCaptureSession`, `BarcodeCaptureState`, `BarcodeGate`, `CameraAccess`, `LabelReader`, `LabelScan`, `NutritionLabel`, `RecognizedPiece`, `ScannedBarcode`, `SupplementLabel` |
| `SpindleVoice` | `engine` | none | `AppleTranscriber`, `TinyASRTranscriber`, `URLSessionVoicePackDownloader`, `VoiceClip`, `VoiceEngine`, `VoiceInputError`, `VoiceLanguagePack`, `VoiceModelFile`, `VoicePackDownloading`, `VoicePackStore`, `VoicePreferences`, `VoiceRecorder`, `VoiceRecording` |
| `SpindleWatch` | `apps` | SpindleDomain, SpindleSync | `SpindleWatchApp` |

## 5. Canonical agent skills (`.agents/skills/`)

| Skill | Purpose |
| --- | --- |
| `council` | Cost-efficient cross-lab LLM Council for hard architectural, UX, or algorithm decisions. Independent proposals, blind anonymous ranking, and chairman synthesis into an ADR or HTML pitch brief. |
| `course-correct` | Triggered whenever the owner corrects an agent mistake or redirects behavior. Analyzes root cause and encodes the fix at the strongest possible rung of Lauren Tan's Trust Pyramid. |
| `design-review` | Review or simplify an existing Spindle screen for native quality, clarity, calm and accessibility. Use when a screen feels cluttered, loud, generic, confusing or web-like, or before shipping a UI change. |
| `diagnosing-bugs` | Diagnosis loop for bugs, flaky tests and performance regressions. Use when something is broken, crashing, wrong or slow and the cause is not already proven. |
| `grill-me` | Business-system requirements interview with the Product Owner. Interviews strictly on user outcomes, observable behavior, ADHD experience, and outcome trade-offs; never asks implementation questions. |
| `handoff-issue` | Post a deterministic, machine-readable `<!-- AGENT-HANDOFF -->` checkpoint on a GitHub Issue so any other agent (including smaller models) can resume work with zero lost context. |
| `harness-feedback` | Agentic harness feedback loop. Log environment friction, promote recurring issues into deterministic Layer 1/2 checks or scripts, and verify improvements across all supported harnesses. |
| `ios-accessibility` | Expert guidance on iOS accessibility best practices, patterns, and implementation. Use when developers mention: (1) iOS accessibility, VoiceOver, Dynamic Type, or assistive technologies, (2) accessibility labels, traits, hints, or values, (3) automated accessibility testing, auditing, or manual testing, (4) Switch Control, Voice Control, or Full Keyboard Access, (5) inclusive design or accessibility culture, (6) making apps work for users with disabilities. |
| `pick-issue` | Multi-agent coordination skill to select and claim the highest-priority ready GitHub Issue, read any prior agent handoff checkpoints, and set up the working branch cleanly. |
| `prototype` | Build a throwaway prototype that answers one design question. Use to compare different layouts for a screen, or to feel out a state model or scoring rule before building it. |
| `publish-brief` | Publish a single-file, mobile-friendly visual HTML brief (spec pitch, UI prototype, council comparison, or UAT summary) to GitHub Pages instead of handing the owner a wall of Markdown. |
| `record-adr` | Record durable architectural or owner product decisions as concise ADRs under docs/decisions/ without creating ADR spam for trivial changes. |
| `retro-learn` | Continual-learning retrospective skill (inspired by poteto/continual-learning). Converts repeated agent mistakes or review findings into mechanical SwiftLint/arch-check rules instead of prose bloat. |
| `review-slice` | Zero-trust adversarial cross-model reviewer for vertical-slice PRs. Must run on a different model family from the implementer, ignores PR claims/docs, and verifies only code, tests, diffs, and independent check runs. |
| `rpi-implement` | Dex Horthy / HumanLayer Implement phase. Execute an approved `.agents/artifacts/issue-<N>/plan.md` step-by-step using TDD and deterministic checks, preferably from a fresh context window. |
| `rpi-plan` | Dex Horthy / HumanLayer Plan phase. Turn `.agents/artifacts/issue-<N>/research.md` and the GitHub Issue into an explicit, step-by-step, TDD-ordered `.agents/artifacts/issue-<N>/plan.md`. |
| `rpi-research` | Dex Horthy / HumanLayer Research phase. Read-only codebase and issue investigation that writes a compact `.agents/artifacts/issue-<N>/research.md` artifact without modifying source code. |
| `show-me-your-work` | Maintain a concise TSV decision trail for long-running or multi-phase autonomous runs so humans and incoming agents can audit what was decided, why, and on what evidence. |
| `spindle-design-patterns` | Spindle screen recipes, user flows, calls to action and visual signature for iOS and Watch. Use before designing, building or restructuring any screen, card, sheet, chart, empty state, notification or Clew reply in Apps/. |
| `swift-charts` | Designs, builds, and reviews charts made with Apple's Swift Charts framework, including custom charts from a screenshot or mockup, chart accessibility (VoiceOver, Audio Graphs), and which APIs exist on which OS version. Use when reading, writing, designing, or reviewing code that imports Charts, or when deciding whether Swift Charts can produce a given chart design. |
| `swiftui-pro` | Comprehensively reviews SwiftUI code for best practices on modern APIs, maintainability, and performance. Use when reading, writing, or reviewing SwiftUI projects. |
| `tdd` | Strict vertical-slice Red-Green TDD and Spec-Driven Development workflow using Swift Testing (`import Testing`), property tests, and mutation checks. |
| `to-issues` | Decompose an approved `type:spec` GitHub Issue into a feature integration branch (`feat/issue-<N>-<slug>`) and small, independently testable vertical-slice issues (`type:slice`, `status:ready`, `agent:claimable`). |
| `to-spec` | Convert a clarified feature idea into a formal Spindle specification GitHub Issue (`type:spec`) grounded in SCOPE.md, GLOSSARY.md, and existing package boundaries. |
| `triage-issue` | Drain Queue 1 (`queue:triage`). Reproduce bugs, verify SCOPE.md fit, ask clarifying questions (in GitHub comments for external users or in chat for the owner), and promote complete issues to `queue:implementation`. |
| `uat-feature` | Independent multi-level feature UAT reviewer. Runs after all slices merge into feat/issue-<N>-<slug>, ignores implementer claims, sweeps every state/flow/action sequence in specs/feature-map.json on the real iOS app, and approves merge into develop. |
| `unslop` | Cut AI writing tells from commits, PR descriptions, docs, walkthroughs, and comments. Apply before every commit, handoff, or PR. |
| `update-deps` | Safely update Homebrew dev tools (Brewfile), mise config, and SwiftPM dependencies with full verification and automatic rollback on failure. |
| `verify-and-ship` | Poteto + T3 Code verification-first shipping workflow. Strips slop, runs deterministic checks, walks Hit Every Surface, opens a clean PR, and updates the linked GitHub Issue. |
| `verify-app` | Build, boot, and interactively click through SpindleIOS in the iOS Simulator across T3 Code, OpenCode, Codex, Antigravity, and Claude Code to prove UI flows work at runtime. |
| `watchos-design-guidelines` | Apple Human Interface Guidelines for Apple Watch. Use when building watchOS apps, complications, or workout features. Triggers on tasks involving Watch UI, Digital Crown, glanceable interfaces, or wrist-based interactions. |
| `writing-for-agents` | How to write documents agents follow reliably. Use when creating or editing a skill, AGENTS.md, CLAUDE.md or a prompt, including Clew's system prompt. |
| `writing-for-interfaces` | Use when someone asks to write, rewrite, review, or improve text that appears inside a product or interface. Examples: "review the UX copy", "is there a better way to phrase this", "rewrite this error message", "write copy for this screen/flow/page", reviewing button labels, improving CLI output messages, writing onboarding copy, settings descriptions, or confirmation dialogs. Trigger whenever the request involves wording shown to end users inside software, apps, web, CLI, email notifications, modals, tooltips, empty states, or alerts. Also trigger for vague requests like "review the UX" where interface copy review is implied. Do NOT trigger for content marketing, blog posts, app store listings, API docs, brand guides, cover letters, or interview questions, this is a technical writing skill for interface language. |
