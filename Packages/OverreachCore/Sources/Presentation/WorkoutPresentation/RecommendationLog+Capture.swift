import Domain
import Foundation

/// How exposures of the next-set rule are captured and resolved while a workout is open (ADR-0073).
extension RecommendationLog {
    private typealias Outcome = RecommendationRecord.SetOutcome

    /// The draft's action for a set not answered yet. Saving resolves it, so it never reaches history.
    static let unresolved = "unresolved"

    /// A suggestion was displayed. Redraws and resumes reuse the record of an identical proposal.
    mutating func show(_ adjustment: NextSetAdjustment, entryID: UUID, at now: Date) {
        guard !adjustment.isApplied else { return }
        if let index = openRecord(for: adjustment) {
            update(index, to: adjustment)
            if records[index].sets.first?.action != Outcome.withdrawn { return }
        } else if reopen(adjustment) {
            return
        }
        records.append(RecommendationRecord(
            shownAt: now, policy: adjustment.policy, entryID: entryID, sourceSetID: adjustment.sourceID,
            base: adjustment.base.recorded, proposed: adjustment.replacement?.recorded,
            sets: [.init(setID: adjustment.setID, mode: Outcome.manual, wasApplied: false, action: Self.unresolved)]
        ))
    }

    /// The suggestion was applied to `setIDs`: the suggested set, matching ones, or both.
    mutating func apply(
        _ adjustment: NextSetAdjustment, to setIDs: [UUID], automatically: Bool, entryID: UUID, at now: Date
    ) {
        guard !setIDs.isEmpty else { return }
        show(adjustment, entryID: entryID, at: now)
        guard let index = record(containing: adjustment.setID, source: adjustment.sourceID) else { return }
        for setID in setIDs {
            let outcome = Outcome(
                setID: setID, mode: automatically ? Outcome.automatic : Outcome.manual, wasApplied: true,
                action: Outcome.applied
            )
            if let position = records[index].sets.firstIndex(where: { $0.setID == setID }) {
                records[index].sets[position] = outcome
            } else {
                records[index].sets.append(outcome)
            }
        }
    }

    /// **Keep target** or **Undo** on one set.
    mutating func dismiss(_ setID: UUID, source: UUID) {
        guard let index = record(containing: setID, source: source),
              let position = records[index].sets.firstIndex(where: { $0.setID == setID }) else { return }
        records[index].sets[position].action = Outcome.dismissed
    }

    /// The app is about to rewrite these pending sets, so what it suggested for them is taken back.
    mutating func withdrawRewritten(_ setIDs: Set<UUID>) {
        resolve { outcome in
            let isOpen = outcome.action == Self.unresolved || outcome.action == Outcome.applied
            return isOpen && setIDs.contains(outcome.setID) ? Outcome.withdrawn : nil
        }
    }

    /// Brings the records up to date after the workout changed. It never starts a record.
    mutating func reconcile(_ exercises: [DraftExercise], current: (DraftExercise) -> NextSetAdjustment?) {
        let edited = Set(exercises.flatMap(\.sets).filter { $0.hasManualTarget == true }.map(\.id))
        resolve { outcome in
            let isOpen = outcome.action == Self.unresolved || outcome.action == Outcome.applied
            return isOpen && edited.contains(outcome.setID) ? Outcome.changed : nil
        }
        for index in records.indices {
            let record = records[index]
            guard let first = record.sets.first,
                  first.action == Self.unresolved || first.action == Outcome.withdrawn else { continue }
            let exercise = exercises.first { $0.id == record.entryID }
            // Rating the suggested set before ticking it hides the row, but the suggestion still stands.
            let isRated = first.action == Self.unresolved
                && exercise?.sets.contains { $0.id == first.setID && $0.rpe != nil } == true
            let adjustment = (isRated ? exercise?.clearingEffort(of: first.setID) : exercise).flatMap(current)
            let isSamePair = adjustment.map {
                !$0.isApplied && $0.setID == first.setID && $0.sourceID == record.sourceSetID
            } ?? false
            if first.action == Outcome.withdrawn {
                if isSamePair, let adjustment, openRecord(for: adjustment) == nil { _ = reopen(adjustment) }
            } else if let working = exercise?.workingSets,
                      let position = working.firstIndex(where: { $0.id == first.setID }) {
                // Completing it or a later set leaves it to resolve as ignored.
                if working[position...].contains(where: \.isDone) { continue }
                // A rated set shows no row, so a corrected input cannot show it a different suggestion.
                if isSamePair, let adjustment, !isRated || isIdentical(record, adjustment) {
                    update(index, to: adjustment)
                } else {
                    records[index].sets[0].action = Outcome.withdrawn
                }
            } else {
                records[index].sets[0].action = Outcome.withdrawn
            }
        }
    }

    /// The log to save with the workout: every set has its final action.
    func resolved(with exercises: [DraftExercise]) -> RecommendationLog {
        let sets = Dictionary(exercises.flatMap(\.sets).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var log = self
        for index in log.records.indices {
            let proposed = log.records[index].proposed
            for position in log.records[index].sets.indices {
                let outcome = log.records[index].sets[position]
                let set = sets[outcome.setID]
                let isEdited = set?.hasManualTarget == true
                if outcome.action == Self.unresolved {
                    log.records[index].sets[position].action = isEdited ? Outcome.changed : Outcome.ignored
                } else if outcome.action == Outcome.applied, let set,
                          isEdited || set.weightKg != proposed?.weightKg {
                    log.records[index].sets[position].action = Outcome.changed
                }
            }
        }
        return log
    }

    /// An identical proposal keeps the record's ID and policy. A different one for an unanswered set updates it in
    /// place under the same rule revision; under another revision the old record is withdrawn.
    private mutating func update(_ index: Int, to adjustment: NextSetAdjustment) {
        guard records[index].sets.first?.action == Self.unresolved,
              !isIdentical(records[index], adjustment) else { return }
        if records[index].policy == adjustment.policy {
            records[index].base = adjustment.base.recorded
            records[index].proposed = adjustment.replacement?.recorded
        } else {
            records[index].sets[0].action = Outcome.withdrawn
        }
    }

    private mutating func reopen(_ adjustment: NextSetAdjustment) -> Bool {
        guard let index = records.lastIndex(where: {
            $0.sets.first?.setID == adjustment.setID && $0.sourceSetID == adjustment.sourceID
                && $0.sets.first?.action == Outcome.withdrawn && isIdentical($0, adjustment)
        }) else { return false }
        // A change the app rewrote is gone, so the suggestion is unanswered again.
        records[index].sets[0] = .init(
            setID: adjustment.setID, mode: Outcome.manual, wasApplied: false, action: Self.unresolved
        )
        return true
    }

    private func isIdentical(_ record: RecommendationRecord, _ adjustment: NextSetAdjustment) -> Bool {
        record.base == adjustment.base.recorded && record.proposed == adjustment.replacement?.recorded
    }

    /// The one record of this suggested and source set that is not withdrawn.
    private func openRecord(for adjustment: NextSetAdjustment) -> Int? {
        records.lastIndex {
            $0.sets.first?.setID == adjustment.setID && $0.sourceSetID == adjustment.sourceID
                && $0.sets.first?.action != Outcome.withdrawn
        }
    }

    private func record(containing setID: UUID, source: UUID) -> Int? {
        records.lastIndex { record in
            record.sourceSetID == source
                && record.sets.contains { $0.setID == setID && $0.action != Outcome.withdrawn }
        }
    }

    private mutating func resolve(_ action: (RecommendationRecord.SetOutcome) -> String?) {
        for index in records.indices {
            for position in records[index].sets.indices {
                if let value = action(records[index].sets[position]) { records[index].sets[position].action = value }
            }
        }
    }
}

extension DraftExercise {
    fileprivate func clearingEffort(of setID: DraftSet.ID) -> DraftExercise {
        var copy = self
        if let index = copy.sets.firstIndex(where: { $0.id == setID }) { copy.sets[index].rpe = nil }
        return copy
    }
}
