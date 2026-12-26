import Analytics
import Domain
import Foundation

/// Shared strength planning queries for Today and Plan (ADR-0035).
/// Calendar-week adherence and block-week rotation are distinct periods by design.
public enum StrengthPlanningAssessment {
    /// One policy for the inferred rotation shown in Train, Today and Plan (ADR-0035).
    public enum InferredRotation {
        public static let historyDays = 120

        public static func next(
            in record: TrainingRecord, adjustments: [RotationAdjustment], now: Date,
            sessionsAvailable: Bool = true, calendar: Calendar = .current
        ) -> SessionRotation? {
            next(
                sessions: record.sessions, adjustments: adjustments, now: now,
                sessionsAvailable: sessionsAvailable, calendar: calendar
            )
        }

        public static func next(
            sessions: [StrengthSession], adjustments: [RotationAdjustment], now: Date,
            sessionsAvailable: Bool = true, calendar: Calendar = .current
        ) -> SessionRotation? {
            guard sessionsAvailable else { return nil }
            let start = CalendarDay(now, calendar: calendar)
                .adding(days: -historyDays, calendar: calendar).startDate(in: calendar)
            let completed = sessions.filter { $0.startedAt >= start && $0.isCompleted(through: now) }
            return SessionRotation.detect(in: completed, adjustments: adjustments, calendar: calendar)
        }
    }

    public struct CalendarStrength: Hashable, Sendable {
        public let planned: Int
        public let done: Int?
        public let hasDatedAssignments: Bool
        public var remaining: Int? { done.map { max(0, planned - $0) } }
        public var targetMet: Bool? { done.map { planned > 0 && $0 >= planned } }
        /// Required undated block work owed in the calendar week; nil when dated strength is present.
        public var undatedRequiredRemaining: Int? {
            guard !hasDatedAssignments, let remaining, remaining > 0 else { return nil }
            return remaining
        }

        init(progress: WeekProgress?, sessionsAvailable: Bool) {
            planned = progress?.strengthPlanned ?? 0
            done = sessionsAvailable ? progress?.strengthDone : nil
            hasDatedAssignments = progress?.days.contains(where: \.plannedStrength) ?? false
        }
    }

    public struct CalendarAnswer: Sendable {
        public let progress: WeekProgress?
        public let strength: CalendarStrength

        init(progress: WeekProgress?, sessionsAvailable: Bool) {
            self.progress = progress
            strength = CalendarStrength(progress: progress, sessionsAvailable: sessionsAvailable)
        }
    }

    public struct BlockStrength: Sendable {
        public let targetMet: Bool
        public let pending: PendingBlockStrength?
    }

    /// Enriches the already shared calendar-week progress (used by Plan's week strip and owed count).
    public static func calendar(
        _ progress: WeekProgress?, sessionsAvailable: Bool = true
    ) -> CalendarAnswer {
        CalendarAnswer(progress: progress, sessionsAvailable: sessionsAvailable)
    }

    /// Applies calendar-week rules once and returns the count alongside its shared day plan.
    public static func calendar(
        _ inputs: WeekProgress.Inputs, now: Date, sessionsAvailable: Bool = true,
        calendar: Calendar = .current
    ) -> CalendarAnswer {
        var snapshot = inputs
        snapshot.sessionsAvailable = sessionsAvailable
        return Self.calendar(
            WeekProgress.make(snapshot, now: now, calendar: calendar), sessionsAvailable: sessionsAvailable
        )
    }

    /// Block target and rotation use the declared block's own seven-day periods from its start.
    public static func block(
        in block: TrainingBlock?, routines: [Routine], targetSessions: [StrengthSession],
        rotationSessions: [StrengthSession], now: Date, sessionsAvailable: Bool = true,
        calendar: Calendar = .current
    ) -> BlockStrength {
        guard sessionsAvailable, let block else { return BlockStrength(targetMet: false, pending: nil) }
        return BlockStrength(
            targetMet: PlanSchedule.strengthTargetMet(
                in: block, sessions: targetSessions, now: now, calendar: calendar
            ),
            pending: PlanSchedule.pendingStrength(
                in: block, routines: routines, sessions: rotationSessions, now: now, calendar: calendar
            )
        )
    }
}
