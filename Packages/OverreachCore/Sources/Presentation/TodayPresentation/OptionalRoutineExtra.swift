import Analytics
import Domain
import Foundation
import PresentationKit

/// A routine the running block lists as optional (skill, mobility), offered on Today as an extra. It is never the
/// main recommendation and never counts towards the week (`WeekProgress`).
public struct OptionalRoutineExtra: Identifiable, Hashable, Sendable {
    public let routine: Routine
    /// "Optional: Hip mobility"
    public let title: String
    /// "Mobility · Not counted in your week"
    public let detail: String
    /// The latest deterministic comparison with this routine's measurable skill goal.
    public let skillProgress: SkillProgression.Result?

    public var id: UUID { routine.id }

    /// The extras of the block running today, in the order the block lists them. A routine already done today, one
    /// the block also schedules and one that no longer exists are left out. Works for a block with no strength
    /// sessions too: its optional routines are still on offer.
    static func make(
        blocks: [TrainingBlock], routines: [Routine], sessions: [StrengthSession], now: Date, calendar: Calendar
    ) -> [OptionalRoutineExtra] {
        let today = CalendarDay(now, calendar: calendar)
        guard let block = PlanSchedule.runningBlock(blocks, today: today, calendar: calendar),
              !block.optionalRoutineIDs.isEmpty else { return [] }
        let byID = Dictionary(routines.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let doneToday = Set(sessions.filter {
            CalendarDay($0.startedAt, calendar: calendar) == today && $0.startedAt <= now
        }.compactMap(\.routineID))
        var seen = Set<UUID>()
        return block.optionalRoutineIDs.compactMap { id -> OptionalRoutineExtra? in
            guard !block.routineIDs.contains(id), !doneToday.contains(id), let routine = byID[id],
                  seen.insert(id).inserted else { return nil }
            let kind = routine.nonStrengthKindName ?? Routine.Kind.strength.displayName
            let skillProgress = routine.skillGoal.map { goal in
                SkillProgression.assess(goal, in: sessions.filter { $0.routineID == id })
            }
            let progressText = skillProgress.map { "\($0.goalText) · \($0.summary)" }
            return OptionalRoutineExtra(
                routine: routine, title: L10n.format("Optional: {1}", routine.name),
                detail: ([L10n.format("{1} · Not counted in your week", kind)] + [progressText].compactMap { $0 })
                    .joined(separator: " · "), skillProgress: skillProgress
            )
        }
    }
}
