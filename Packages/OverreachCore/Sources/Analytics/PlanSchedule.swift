import Domain
import Foundation

/// The session a training plan has next: which block is running, which week of it, and which routine follows.
public struct PlannedSession: Hashable, Sendable {
    public let block: TrainingBlock
    public let routine: Routine
    /// 1-based week of the block that contains today.
    public let week: Int
    /// The block's length in weeks, when known.
    public let totalWeeks: Int?
}

/// The next rotation slot still needed to meet the strength target in the current block week.
public struct PendingBlockStrength: Hashable, Sendable {
    public let routine: Routine
    public let week: ClosedRange<CalendarDay>
    public let window: ClosedRange<CalendarDay>?

    public func isEligible(on day: CalendarDay) -> Bool {
        (window ?? week).contains(day)
    }

    public func isScheduled(in entries: [PlannedStrength], from today: CalendarDay) -> Bool {
        entries.contains { $0.routineID == routine.id && $0.day >= today && week.contains($0.day) }
    }
}

/// Finds the next planned session (issue #34). Pure, no evidence involved: it only follows the order the user (or
/// their AI) wrote. A block runs from its start for its planned weeks, or until the next block starts. Its routines
/// rotate: the next one follows the routine of the last session started from the block, so a missed day does not
/// skip a session. A block with no strength sessions offers none, and once a week reaches the block's maximum the
/// next session waits for the next week.
public enum PlanSchedule {
    /// Inclusive end of a block's effective period, clipped to the next declared block when it starts sooner.
    public static func effectiveEnd(
        of block: TrainingBlock, among blocks: [TrainingBlock], calendar: Calendar = .current
    ) -> CalendarDay? {
        let nextStart = blocks.filter { $0.isDeclared && $0.start > block.start }.map(\.start).min()
        return [block.end(calendar: calendar), nextStart].compactMap { $0 }.min()?.adding(days: -1, calendar: calendar)
    }

    public static func pendingStrength(
        in block: TrainingBlock, routines: [Routine], sessions: [StrengthSession], now: Date,
        calendar: Calendar = .current
    ) -> PendingBlockStrength? {
        let today = CalendarDay(now, calendar: calendar)
        let completed = sessions.filter { $0.isCompleted(through: now) }
        guard !strengthTargetMet(in: block, sessions: completed, now: now, calendar: calendar),
              let next = next(blocks: [block], routines: routines, sessions: completed, today: today,
                              calendar: calendar) else { return nil }
        let start = block.start.adding(days: (next.week - 1) * 7, calendar: calendar)
        let week = start...start.adding(days: 6, calendar: calendar)
        let window = eligibleWindow(in: block, for: next, weekStart: start, completed: completed, calendar: calendar)
        return PendingBlockStrength(routine: next.routine, week: week, window: window)
    }

    private static func eligibleWindow(
        in block: TrainingBlock, for next: PlannedSession, weekStart: CalendarDay,
        completed: [StrengthSession], calendar: Calendar
    ) -> ClosedRange<CalendarDay>? {
        guard let windows = block.strengthWindows, !windows.isEmpty else { return nil }
        let start = weekStart.startDate(in: calendar)
        let occurrence = 1 + completed.count { $0.routineID == next.routine.id && $0.startedAt >= start }
        let matching = windows.filter { $0.routineID == next.routine.id && $0.occurrence == occurrence }
        guard let window = matching.first(where: { $0.week == next.week }) ?? matching.first(where: { $0.week == nil }),
              (0...6).contains(window.startDay), (window.startDay...6).contains(window.endDay) else { return nil }
        let first = weekStart.adding(days: window.startDay, calendar: calendar)
        let last = weekStart.adding(days: window.endDay, calendar: calendar)
        return first...last
    }

    public static func next(
        blocks: [TrainingBlock], routines: [Routine], sessions: [StrengthSession], today: CalendarDay,
        calendar: Calendar = .current
    ) -> PlannedSession? {
        guard let block = runningBlock(blocks, today: today, calendar: calendar),
              block.plannedSessionsPerWeek > 0 else { return nil }
        let byID = Dictionary(routines.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let rotation = block.routineIDs.filter { byID[$0] != nil }
        guard let first = rotation.first else { return nil }

        let blockStart = block.start.startDate(in: calendar)
        let last = sessions
            .filter { $0.startedAt >= blockStart }
            .filter { session in session.routineID.map(rotation.contains) ?? false }
            .max { $0.startedAt < $1.startedAt }
        var nextID = first
        if let lastID = last?.routineID, let position = rotation.firstIndex(of: lastID) {
            nextID = rotation[(position + 1) % rotation.count]
        }
        guard let routine = byID[nextID] else { return nil }

        let days = calendar.dateComponents([.day], from: blockStart, to: today.startDate(in: calendar)).day ?? 0
        if let maximum = block.maxSessionsPerWeek {
            let weekStart = block.start.adding(days: days / 7 * 7, calendar: calendar)
            let doneThisWeek = sessions.filter { session in
                CalendarDay(session.startedAt, calendar: calendar) >= weekStart
                    && CalendarDay(session.startedAt, calendar: calendar) < today
                    && (session.routineID.map(rotation.contains) ?? false)
            }.count
            guard doneThisWeek < maximum else { return nil }
        }
        return PlannedSession(block: block, routine: routine, week: days / 7 + 1, totalWeeks: block.plannedWeeks)
    }

    /// Whether the block's strength target is complete in the current seven-day block week.
    public static func strengthTargetMet(
        in block: TrainingBlock, sessions: [StrengthSession], now: Date, calendar: Calendar = .current
    ) -> Bool {
        let target = block.plannedSessionsPerWeek
        guard target > 0, !block.routineIDs.isEmpty else { return false }
        let start = block.start.startDate(in: calendar)
        let today = calendar.startOfDay(for: now)
        guard let days = calendar.dateComponents([.day], from: start, to: today).day, days >= 0 else { return false }
        let weekStart = block.start.adding(days: days / 7 * 7, calendar: calendar).startDate(in: calendar)
        let rotation = Set(block.routineIDs)
        return sessions.count(where: { session in
            session.startedAt >= weekStart && session.isCompleted(through: now)
                && (session.routineID.map(rotation.contains) ?? false)
        }) >= target
    }

    /// The declared block that contains `today`: the last one started on or before it, unless it has ended.
    public static func runningBlock(
        _ blocks: [TrainingBlock], today: CalendarDay, calendar: Calendar = .current
    ) -> TrainingBlock? {
        let declared = blocks.filter(\.isDeclared).sorted { $0.start < $1.start }
        guard let block = declared.last(where: { $0.start <= today }) else { return nil }
        if let end = block.end(calendar: calendar), end <= today { return nil }
        return block
    }
}
