import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Proactive Clew signal engine and training progress report")
struct ProactiveClewEngineTests {
    private let now = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Includes a workout exactly at the seven-day progress cutoff")
    func exactSevenDayCutoff() throws {
        let set = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 0,
            mindMuscleConnection: 4,
            perceivedTension: 5,
            muscleGroup: .chest
        )
        let cutoff = WorkoutSession(
            startedAt: now.addingTimeInterval(-7 * 86400),
            durationMinutes: 45,
            sets: [set]
        )
        let before = WorkoutSession(
            startedAt: now.addingTimeInterval(-7 * 86400 - 1),
            durationMinutes: 45,
            sets: [set]
        )
        let report = ProactiveClewEngine.analyzeProgress(sessions: [cutoff, before], now: now)
        #expect(report.sessionsLast14Days == 2)
        #expect(report.workingSetsLast7Days == 1)
    }

    @Test("A plan ending exactly now is not counted as upcoming")
    func planEndingAtReferenceTimeIsNotUpcoming() throws {
        let plan = PlannedActivityBlock(
            activityKind: .gym,
            startDate: now.addingTimeInterval(-3600),
            endDate: now,
            createdAt: now.addingTimeInterval(-7200)
        )
        let signals = try ProactiveClewEngine.signals(
            sessions: makeFlatBenchSessions(),
            snapshots: [],
            plans: [plan],
            busyWindows: [],
            now: now
        )

        #expect(signals.contains { $0.kind == .weekPlanning })
    }

    @Test("Detects calendar conflicts, recovery dips, plateaus, and weekly volume by muscle")
    func detectsProactiveSignalsAndProgress() throws {
        let block = PlannedActivityBlock(
            activityKind: .gym,
            startDate: now.addingTimeInterval(3600),
            endDate: now.addingTimeInterval(7200),
            calendarEventId: "clew-workout",
            createdAt: now
        )
        let conflict = CalendarBusyWindow(
            id: "mtg-1",
            calendarId: "work",
            title: "Team Sync",
            startDate: now.addingTimeInterval(4500),
            endDate: now.addingTimeInterval(6300)
        )
        let sessions = try makeFlatBenchSessions()
        let lowSleep = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: now, calendar: .current),
            day: now,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: 5.2, bedtimeHour24: 23.5)
        )
        let signals = ProactiveClewEngine.signals(
            sessions: sessions,
            snapshots: [lowSleep],
            plans: [block],
            busyWindows: [conflict],
            now: now
        )
        #expect(signals.first?.kind == .calendarConflict)
        #expect(signals.contains { $0.kind == .recoveryAdjustment })
        #expect(signals.contains { $0.kind == .progressPlateau })

        let report = ProactiveClewEngine.analyzeProgress(sessions: sessions, now: now)
        #expect(report.sessionsLast14Days == 3)
        #expect(report.workingSetsLast7Days == 2)
        #expect(report.stalledExercises == ["Bench Press"])
    }

    @Test("Ignores prior-day health snapshots and future-dated workouts in signals and plateaus")
    func ignoresStaleSnapshotsAndFutureWorkouts() throws {
        let flat = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 0,
            mindMuscleConnection: 4,
            perceivedTension: 5,
            muscleGroup: .chest
        )
        let futureSessions = [1.0, 3.0, 5.0].map {
            WorkoutSession(startedAt: now.addingTimeInterval($0 * 86400), durationMinutes: 45, sets: [flat])
        }
        let yesterdayMidnight = Calendar.current.startOfDay(for: now).addingTimeInterval(-86400)
        let earlyMorning = Calendar.current.startOfDay(for: now).addingTimeInterval(6 * 3600)
        let priorDaySleep = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: yesterdayMidnight, calendar: .current),
            day: yesterdayMidnight,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: 4.5, bedtimeHour24: 23.5)
        )
        let signals = ProactiveClewEngine.signals(
            sessions: futureSessions,
            snapshots: [priorDaySleep],
            plans: [],
            busyWindows: [],
            now: earlyMorning
        )
        #expect(!signals.contains { $0.kind == .recoveryAdjustment })
        #expect(!signals.contains { $0.kind == .progressPlateau })

        let report = ProactiveClewEngine.analyzeProgress(sessions: futureSessions, now: now)
        #expect(report.sessionsLast14Days == 0)
        #expect(report.workingSetsLast7Days == 0)
        #expect(report.stalledExercises.isEmpty)
    }

    @Test("Ignores calendar blocks ending exactly at now when scanning conflicts")
    func ignoresBlockEndingExactlyAtNow() {
        let endingNow = PlannedActivityBlock(
            activityKind: .gym,
            startDate: now.addingTimeInterval(-3600),
            endDate: now
        )
        let overlap = CalendarBusyWindow(
            id: "meeting",
            calendarId: "work",
            startDate: now.addingTimeInterval(-1800),
            endDate: now.addingTimeInterval(1800)
        )
        let signals = ProactiveClewEngine.signals(
            sessions: [],
            snapshots: [],
            plans: [endingNow],
            busyWindows: [overlap],
            now: now
        )
        #expect(!signals.contains { $0.kind == .calendarConflict })
    }

    @Test("Ignores Clew's own calendar event and flags stress at the recovery threshold")
    func ignoresOwnedEventAndFlagsHighStress() {
        let plan = PlannedActivityBlock(
            activityKind: .gym,
            startDate: now.addingTimeInterval(3600),
            endDate: now.addingTimeInterval(7200),
            calendarEventId: "clew-workout",
            createdAt: now
        )
        let ownedEvent = CalendarBusyWindow(
            id: "clew-workout",
            calendarId: "personal",
            startDate: plan.startDate,
            endDate: plan.endDate
        )
        let snapshot = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: now, calendar: .current),
            day: now,
            steps: 0,
            activeEnergyKcal: 0,
            mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 4)
        )
        let signals = ProactiveClewEngine.signals(
            sessions: [],
            snapshots: [snapshot],
            plans: [plan],
            busyWindows: [ownedEvent],
            now: now
        )
        #expect(!signals.contains { $0.kind == .calendarConflict })
        #expect(signals.contains { $0.kind == .recoveryAdjustment })

        let adjacentBusy = CalendarBusyWindow(
            id: "back-to-back",
            calendarId: "work",
            startDate: now,
            endDate: plan.startDate
        )
        let adjacentSignals = ProactiveClewEngine.signals(
            sessions: [],
            snapshots: [],
            plans: [plan],
            busyWindows: [adjacentBusy],
            now: now
        )
        #expect(!adjacentSignals.contains { $0.kind == .calendarConflict })
    }

    @Test("A lift that gained exactly 0.1 kg over three sessions still counts as stalled")
    func tinyGainIsStillAStall() throws {
        // Epley estimates: 50 kg x 9 is 65.0 kg and 46.5 kg x 12 is 65.1 kg.
        let sessions = try [(-9.0, 50.0, 9), (-5.0, 50.0, 9), (-2.0, 46.5, 12)].map { offset, load, reps in
            try WorkoutSession(
                startedAt: now.addingTimeInterval(offset * 86400),
                durationMinutes: 45,
                sets: [ExerciseSetLog(
                    exerciseName: "Bench Press",
                    loadKg: load,
                    reps: reps,
                    rir: 1,
                    mindMuscleConnection: 4,
                    perceivedTension: 4,
                    muscleGroup: .chest
                )]
            )
        }
        let report = ProactiveClewEngine.analyzeProgress(sessions: sessions, now: now)
        #expect(report.stalledExercises == ["Bench Press"])
        #expect(report.progressingExercises.isEmpty)
    }

    @Test("A lift that gained exactly 0.5 kg over three sessions is neither progressing nor stalled")
    func halfKiloGainIsNeither() throws {
        // Epley estimates: 50 kg x 12 is 70.0 kg and 58.75 kg x 6 is 70.5 kg.
        let sessions = try [(-9.0, 50.0, 12), (-5.0, 50.0, 12), (-2.0, 58.75, 6)].map { offset, load, reps in
            try WorkoutSession(
                startedAt: now.addingTimeInterval(offset * 86400),
                durationMinutes: 45,
                sets: [ExerciseSetLog(
                    exerciseName: "Bench Press",
                    loadKg: load,
                    reps: reps,
                    rir: 1,
                    mindMuscleConnection: 4,
                    perceivedTension: 4,
                    muscleGroup: .chest
                )]
            )
        }
        let report = ProactiveClewEngine.analyzeProgress(sessions: sessions, now: now)
        #expect(report.stalledExercises.isEmpty)
        #expect(report.progressingExercises.isEmpty)
    }

    private func makeFlatBenchSessions() throws -> [WorkoutSession] {
        let flat = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 0,
            mindMuscleConnection: 4,
            perceivedTension: 5,
            muscleGroup: .chest
        )
        return [-9.0, -5.0, -2.0].map {
            WorkoutSession(startedAt: now.addingTimeInterval($0 * 86400), durationMinutes: 45, sets: [flat])
        }
    }
}

extension ProactiveClewEngineTests {
    @Test("A lift that was dropped over four weeks ago is not stalled")
    func droppedLiftIsNotStalled() throws {
        let sessions = try makeFlatBenchSessions()
        func stalled(after days: Double) -> [String] {
            ProactiveClewEngine.analyzeProgress(sessions: sessions, now: now.addingTimeInterval(days * 86400))
                .stalledExercises
        }
        #expect(stalled(after: 26) == ["Bench Press"])
        #expect(stalled(after: 26.1).isEmpty)
    }

    @Test("Includes a workout exactly fourteen days old")
    func boundaryProactiveCheck() throws {
        let now = Date(timeIntervalSince1970: 1_765_411_200)
        let exact14DaysAgo = now.addingTimeInterval(-14 * 86400)
        let set = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4,
            muscleGroup: .quads
        )
        let session = WorkoutSession(
            startedAt: exact14DaysAgo,
            durationMinutes: 45,
            sets: [set]
        )
        let nowSession = WorkoutSession(startedAt: now, durationMinutes: 30, sets: [set])
        let report = ProactiveClewEngine.analyzeProgress(sessions: [session, nowSession], now: now)
        #expect(report.sessionsLast14Days == 2)
    }
}
