import Analytics
import Domain
import Foundation
import PresentationKit

extension WorkoutModel {
    /// Heuristic (`cycle-symptoms`): the effort limit of a session trained by effort.
    static let byEffortRPE = 7.0

    /// Today's choice, when the logged symptoms still call for it. The stored plan is never changed.
    func chosenCycleOption(for routine: Routine, now: Date) async -> CycleSessionOption? {
        guard routine.effectiveKind == .strength, let cycleLogs,
              let profile = try? await profiles?.profile(), profile.readsCycleData else { return nil }
        let day = CalendarDay(now)
        guard let log = try? await cycleLogs.cycleLogs(in: day...day).last,
              CycleSymptomDays.meetsThreshold(log.symptoms) else { return nil }
        return log.sessionOption
    }

    /// `byEffort` drops the target loads and caps the effort; `fewerSets` drops one working set, never the last one.
    /// Either session is a reduced day, which does not count for progression.
    static func applying(_ option: CycleSessionOption?, to draft: DraftExercise) -> DraftExercise {
        var draft = draft
        switch option {
        case .byEffort:
            draft.target.sets = draft.target.sets.map { set in
                var set = set
                set.weightKg = nil
                set.targetRPE = min(set.targetRPE, byEffortRPE)
                return set
            }
            draft.sets.removeAll(where: \.isWarmUp)
            draft.warmUpPlan = []
            for index in draft.sets.indices { draft.sets[index].weightKg = nil }
        case .fewerSets:
            guard draft.workingSets.count > 1, let last = draft.sets.lastIndex(where: { !$0.isWarmUp }) else {
                return draft
            }
            draft.sets.remove(at: last)
            if draft.target.sets.count > 1 { draft.target.sets.removeLast() }
        case .keep, .easyRun, .rest, nil:
            return draft
        }
        draft.isReducedDay = true
        draft.firstProgressionChoices = []
        draft.setsBeforeProgressionChoice = []
        return draft
    }
}

extension TargetSummary {
    /// The target without loads, for a session trained by effort.
    func byEffort() -> TargetSummary {
        var summary = self
        summary.targetLine = L10n.text("By effort, at most RPE 7")
        return summary
    }
}
