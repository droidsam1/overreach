import Foundation
import Domain
import Analytics

extension PlanModel {
    func interruptionProgressRows(_ progress: [(block: TrainingBlock, weeks: [PlanWeek])], now: Date) async
        -> [ImportedPlanProgressRow] {
        let today = CalendarDay(now, calendar: calendar)
        let first = progress.compactMap { $0.weeks.last(where: { !$0.isCurrent })?.start }.min()
        let checkIns: [CheckIn]?
        if let adherenceCheckIns, let first, first <= today {
            checkIns = try? await adherenceCheckIns.checkIns(in: first...today)
        } else {
            checkIns = nil
        }
        return ImportedPlanProgressRow.availableRows(
            progress, in: calendar, checkIns: checkIns, maintenance: profile.strengthMaintenance
        )
    }

    private func interruptionKey(_ block: CalendarDay, week: Int) -> String {
        "plan.interruption.\(block.year)-\(block.month)-\(block.day).\(week)"
    }

    public func visibleInterruption(for row: ImportedPlanProgressRow) -> InterruptedWeekExplanation? {
        guard let explanation = row.interruption,
              !dismissedInterruptions.contains(interruptionKey(row.id, week: explanation.week)),
              !UserDefaults.standard.bool(forKey: interruptionKey(row.id, week: explanation.week))
        else { return nil }
        return explanation
    }

    public func dismissInterruption(block: CalendarDay, week: Int) {
        let key = interruptionKey(block, week: week)
        dismissedInterruptions.insert(key)
        UserDefaults.standard.set(true, forKey: key)
    }
}
