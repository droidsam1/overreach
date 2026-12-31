import Domain
import Foundation

/// Where one exercise stands: the settings it is progressed with and whether it is progressing, holding or stalled.
/// The one answer the logger, Plan, the deload advice and the AI context use (ADR-0035).
public struct LiftStatus: Hashable, Sendable {
    public static let recentDays = 28
    public static let rotationHistoryDays = 120

    public let exerciseID: UUID
    /// Exposures that count for progression, oldest first.
    public let history: [ExerciseExposure]
    public let settings: ProgressionSettings
    public let status: ExerciseStatus
    public let trainedRecently: Bool
    public let facts: StallFacts?

    public var stallExplanation: StallExplanation? {
        StallDetection.explanation(exerciseID: exerciseID, history: history, status: status, facts: facts)
    }

    public var isStalled: Bool { status.isStalled }
    public var lastTrained: Date? { history.last?.date }

    /// The status of `history` judged with `settings` (the logger passes the settings of the session in progress).
    public static func assess(
        exerciseID: UUID, history: [ExerciseExposure], settings: ProgressionSettings, now: Date,
        lookbackDays: Int = recentDays, weeklyFractionalSets: Double? = nil, allowsSetIncrease: Bool = true,
        symptomDays: Set<CalendarDay> = [], calendar: Calendar = .current
    ) -> Self {
        let earliest = now.addingTimeInterval(-ProgressionTargets.historyWindow)
        let recentHistory = history.filter { (earliest...now).contains($0.date) }
        let trainedRecently = recentHistory.last.map {
            now.timeIntervalSince($0.date) <= Double(lookbackDays) * 86_400
        } ?? false
        let assessment = trainedRecently ? StallDetection.assessment(
            history: recentHistory, settings: settings, weeklyFractionalSets: weeklyFractionalSets,
            allowsSetIncrease: allowsSetIncrease, symptomDays: symptomDays, calendar: calendar
        )
            : (.notEnoughData, nil)
        return Self(
            exerciseID: exerciseID, history: recentHistory, settings: settings, status: assessment.status,
            trainedRecently: trainedRecently, facts: assessment.facts
        )
    }

    /// Every exercise trained in `index`, each judged with the settings of the latest session that trained it: its
    /// routine's prescription and the declared focus, as the logger set its targets.
    public static func assessAll(
        index: ExposureIndex, exercises: [UUID: Exercise], stored: [UUID: ProgressionSettings], routines: [Routine],
        now: Date, lookbackDays: Int = recentDays, weightUnit: WeightUnit = .kilograms,
        calendar: Calendar = .current, profile: AthleteProfile? = nil, symptomDays: Set<CalendarDay> = []
    ) -> [Self] {
        let routineByID = Dictionary(routines.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return index.progressionExerciseIDs.map { id in
            let session = index.lastProgressionSession(of: id)
            let routine = session?.routineID.flatMap { routineByID[$0] }
            let settings = ProgressionTargets.settings(
                for: exercises[id], stored: stored[id], focus: stored[id]?.focus ?? session?.focus ?? routine?.focus,
                prescription: routine?.prescription(for: id), weightUnit: weightUnit
            )
            let volume = MuscleBalance.WeeklyMuscleVolume.forLift(
                id, sessions: index.sessions, exercises: exercises, now: now, calendar: calendar
            )
            return assess(
                exerciseID: id, history: index.progressionExposures(of: id), settings: settings, now: now,
                lookbackDays: lookbackDays, weeklyFractionalSets: volume?.sets,
                allowsSetIncrease: volume?.includesReducedWork != true
                    && allowsSetIncrease(profile: profile, now: now, calendar: calendar),
                symptomDays: symptomDays, calendar: calendar
            )
        }
        .sorted { $0.exerciseID.uuidString < $1.exerciseID.uuidString }
    }

    /// Respect accepted recovery and maintenance periods when suggesting more work.
    public static func allowsSetIncrease(profile: AthleteProfile?, now: Date, calendar: Calendar = .current) -> Bool {
        guard let profile else { return true }
        let day = CalendarDay(now, calendar: calendar)
        return !profile.deloads.contains { $0.contains(day, calendar: calendar) }
            && profile.strengthMaintenance?.contains(day) != true
    }

    /// The current block's routines, a dated routine, a repeated rotation, or the last used routine.
    /// With no such structure, recency alone determines whether a lift counts.
    public static func currentExerciseIDs(
        sessions: [StrengthSession], routines: [Routine], profile: AthleteProfile?, now: Date,
        calendar: Calendar = .current
    ) -> Set<UUID>? {
        let today = CalendarDay(now, calendar: calendar)
        let byID = Dictionary(routines.map { ($0.id, $0.exerciseIDs) }, uniquingKeysWith: { first, _ in first })
        let block = PlanSchedule.runningBlock(profile?.declaredBlocks ?? [], today: today, calendar: calendar)
        let assigned = profile?.goal?.scheduledStrength.first { $0.day == today }?.routineID
        let planned = (block?.routineIDs ?? []) + (assigned.map { [$0] } ?? [])
        let templates = planned.compactMap { byID[$0] }
        if !templates.isEmpty { return Set(templates.flatMap { $0 }) }

        let start = today.adding(days: -rotationHistoryDays, calendar: calendar).startDate(in: calendar)
        let recent = sessions.filter { $0.startedAt >= start && $0.isCompleted(through: now) }
            .sorted { $0.startedAt > $1.startedAt }
        if let rotation = SessionRotation.detect(in: recent) {
            return Set(rotation.order.flatMap { slot -> [UUID] in
                guard let latest = recent.first(where: { SessionRotation.slot(for: $0).id == slot.id })
                else { return [] }
                return latest.routineID.flatMap { byID[$0] } ?? latest.entries.map(\.exerciseID)
            })
        }
        return recent.first?.routineID.flatMap { byID[$0] }.map(Set.init)
    }
}
