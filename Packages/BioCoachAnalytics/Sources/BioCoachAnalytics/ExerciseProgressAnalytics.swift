public import BioCoachDomain
public import Foundation

/// Deterministic FitNotes-style exercise history, PR detection, and daily workout lookup.
public enum ExerciseProgressAnalytics {
    /// Returns whether a logged set matches the target exercise by catalog ID or normalized name.
    public static func matches(
        set: ExerciseSetLog,
        exerciseName: String,
        exerciseID: String? = nil
    ) -> Bool {
        let targetID = normalizedID(exerciseID ?? ExerciseCatalog.match(name: exerciseName)?.id)
        let setID = normalizedID(set.exerciseID ?? ExerciseCatalog.match(name: set.exerciseName)?.id)
        if let targetID, let setID, targetID == setID {
            return true
        }
        return normalizeName(set.exerciseName) == normalizeName(exerciseName)
    }

    /// Returns chronological history records for one exercise (oldest to newest for charting).
    public static func history(
        forExerciseName name: String,
        exerciseID: String? = nil,
        in sessions: [WorkoutSession]
    ) -> [ExerciseSessionRecord] {
        sessions
            .sorted(by: WorkoutSession.chronologicalOrder)
            .compactMap { session in
                let matched = session.sets.filter {
                    matches(set: $0, exerciseName: name, exerciseID: exerciseID)
                }
                guard !matched.isEmpty else { return nil }
                return ExerciseSessionRecord(sessionID: session.id, date: session.startedAt, sets: matched)
            }
    }

    /// Returns the most recent session for an exercise strictly before `referenceDate` (or latest overall).
    public static func lastSession(
        forExerciseName name: String,
        exerciseID: String? = nil,
        before referenceDate: Date? = nil,
        in sessions: [WorkoutSession]
    ) -> ExerciseSessionRecord? {
        let records = history(forExerciseName: name, exerciseID: exerciseID, in: sessions)
        guard let referenceDate else { return records.last }
        return records.last { $0.date < referenceDate }
    }

    /// Computes all-time personal records for an exercise across non-warmup sets.
    public static func personalRecords(
        forExerciseName name: String,
        exerciseID: String? = nil,
        in sessions: [WorkoutSession]
    ) -> ExerciseAllTimePRs {
        let records = history(forExerciseName: name, exerciseID: exerciseID, in: sessions)
        let workingSets = records.flatMap(\.sets).filter { !$0.isWarmup }
        guard !workingSets.isEmpty else {
            return ExerciseAllTimePRs(sessionCount: records.count)
        }
        let bestWeightSet = workingSets.max { ($0.loadKg, $0.reps) < ($1.loadKg, $1.reps) }
        return ExerciseAllTimePRs(
            maxWeightKg: bestWeightSet?.loadKg,
            maxWeightReps: bestWeightSet?.reps,
            bestEstimated1RMKg: workingSets.map(\.estimatedOneRepMaxKg).max(),
            maxSetVolumeKg: workingSets.map(\.setVolumeKg).max(),
            maxReps: workingSets.map(\.reps).max(),
            totalWorkingSets: workingSets.count,
            sessionCount: records.count
        )
    }

    /// Detects PR milestones broken by `candidate` relative to all prior non-warmup working sets.
    public static func prBadges(
        for candidate: ExerciseSetLog,
        in sessions: [WorkoutSession],
        excludingSessionID: UUID? = nil,
        priorTo cutoffDate: Date? = nil,
        priorSameSessionSets: [ExerciseSetLog] = []
    ) -> [ExercisePRKind] {
        guard !candidate.isWarmup, candidate.loadKg > 0 else { return [] }
        let priorFromHistory = priorWorkingSets(
            for: candidate,
            in: sessions,
            excludingSessionID: excludingSessionID,
            priorTo: cutoffDate
        )
        let priorFromSession = priorSameSessionSets.filter { set in
            set.id != candidate.id && !set.isWarmup && matches(
                set: set,
                exerciseName: candidate.exerciseName,
                exerciseID: candidate.exerciseID
            )
        }
        let priorSets = priorFromHistory + priorFromSession
        guard !priorSets.isEmpty else { return [.maxWeight] }
        return computePRBadges(candidate: candidate, priorSets: priorSets)
    }

    /// Returns all workout sessions recorded on the given calendar day.
    public static func sessions(
        on day: Date,
        in sessions: [WorkoutSession],
        calendar: Calendar
    ) -> [WorkoutSession] {
        sessions
            .filter { calendar.isDate($0.startedAt, inSameDayAs: day) }
            .sorted(by: WorkoutSession.chronologicalOrder)
    }

    /// Returns `YYYY-MM-DD` day identifiers that have at least one logged set.
    public static func loggedDayIDs(
        in sessions: [WorkoutSession],
        calendar: Calendar
    ) -> Set<String> {
        Set(
            sessions
                .filter { !$0.sets.isEmpty }
                .map { DailyHealthSnapshot.dayIdentifier(for: $0.startedAt, calendar: calendar) }
        )
    }

    private static func priorWorkingSets(
        for candidate: ExerciseSetLog,
        in sessions: [WorkoutSession],
        excludingSessionID: UUID?,
        priorTo cutoffDate: Date?
    ) -> [ExerciseSetLog] {
        sessions
            .filter { session in
                let notExcluded = excludingSessionID.map { session.id != $0 } ?? true
                let beforeCutoff = cutoffDate.map { session.startedAt < $0 } ?? true
                return notExcluded && beforeCutoff
            }
            .flatMap(\.sets)
            .filter { set in
                !set.isWarmup && matches(
                    set: set,
                    exerciseName: candidate.exerciseName,
                    exerciseID: candidate.exerciseID
                )
            }
    }

    private static func computePRBadges(
        candidate: ExerciseSetLog,
        priorSets: [ExerciseSetLog]
    ) -> [ExercisePRKind] {
        var badges: [ExercisePRKind] = []
        if let prevWeight = priorSets.map(\.loadKg).max(), candidate.loadKg > prevWeight {
            badges.append(.maxWeight)
        }
        if
            let prev1RM = priorSets.map(\.estimatedOneRepMaxKg).max(),
            candidate.estimatedOneRepMaxKg > prev1RM + 0.05
        {
            badges.append(.estimatedOneRepMax)
        }
        if let prevVolume = priorSets.map(\.setVolumeKg).max(), candidate.setVolumeKg > prevVolume + 0.05 {
            badges.append(.maxSetVolume)
        }
        return badges
    }

    private static func normalizeName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func normalizedID(_ id: String?) -> String? {
        guard let trimmed = id?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed.lowercased()
    }
}
