import Analytics
import Domain

/// Next-set pilot counts over the saved workouts of one backup (ADR-0073, "Replay"). Holds no identifiers.
struct PilotCounts: Equatable {
    enum Mode: Int, CaseIterable {
        case manual, automatic, unknown

        init(_ raw: String) {
            switch raw {
            case RecommendationRecord.SetOutcome.manual: self = .manual
            case RecommendationRecord.SetOutcome.automatic: self = .automatic
            default: self = .unknown
            }
        }
    }

    enum Direction: Int, CaseIterable { case increase, reduction }

    enum Action: CaseIterable { case applied, changed, dismissed, ignored, unknown }

    /// A missing revision is an unknown policy. A family this build does not know is not echoed: it is free text.
    struct Policy: Hashable {
        var isKnownFamily: Bool
        var revision: Int?

        init(_ policy: PolicyRevision?) {
            isKnownFamily = policy?.family == IntraSessionAdjustment.policy.family
            revision = policy?.revision
        }
    }

    struct Group: Hashable {
        var policy: Policy
        var mode: Mode
        /// `nil` for advice without a new target.
        var direction: Direction?
    }

    struct Tally: Equatable {
        /// Records, grouped by their first set.
        var exposures = 0
        var actions: [Action: Int] = [:]
        /// Sets where the change was applied: the denominator of `overridden` and `followed`.
        var appliedSets = 0
        var overridden = 0
        var followed = 0
        var rated = 0
        var withinBand = 0
        var exhausted = 0
        var withReps = 0
        var missedReps = 0

        var missingRating: Int { followed - rated }

        static func + (lhs: Tally, rhs: Tally) -> Tally {
            var sum = lhs
            sum.exposures += rhs.exposures
            sum.actions.merge(rhs.actions, uniquingKeysWith: +)
            sum.appliedSets += rhs.appliedSets
            sum.overridden += rhs.overridden
            sum.followed += rhs.followed
            sum.rated += rhs.rated
            sum.withinBand += rhs.withinBand
            sum.exhausted += rhs.exhausted
            sum.withReps += rhs.withReps
            sum.missedReps += rhs.missedReps
            return sum
        }
    }

    var savedWorkouts = 0
    var recordedWorkouts = 0
    var startedAutomatic = 0
    var unsupportedLogs = 0
    var otherKindRecords = 0
    var withdrawnSets = 0
    var groups: [Group: Tally] = [:]

    init(sessions: [StrengthSession]) {
        savedWorkouts = sessions.count
        for session in sessions {
            guard let log = session.recommendationLog else { continue }
            guard log.version <= RecommendationLog.currentVersion else {
                unsupportedLogs += 1
                continue
            }
            recordedWorkouts += 1
            if log.automaticAtStart { startedAutomatic += 1 }
            let sets = Dictionary(
                session.entries.flatMap(\.sets).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
            )
            for record in log.records { add(record, sets: sets) }
        }
    }

    private mutating func add(_ record: RecommendationRecord, sets: [WorkoutSet.ID: WorkoutSet]) {
        guard record.kind == RecommendationRecord.nextSetKind else {
            otherKindRecords += 1
            return
        }
        let policy = Policy(record.policy)
        let direction = record.proposed.map { Self.direction(from: record.base, to: $0) }
        for (position, outcome) in record.sets.enumerated() {
            guard outcome.action != RecommendationRecord.SetOutcome.withdrawn else {
                withdrawnSets += 1
                continue
            }
            let group = Group(policy: policy, mode: Mode(outcome.mode), direction: direction)
            if position == 0 {
                groups[group, default: Tally()].exposures += 1
                if record.proposed != nil {
                    groups[group, default: Tally()].actions[Self.action(outcome.action), default: 0] += 1
                }
            }
            if outcome.wasApplied, let proposed = record.proposed {
                groups[group, default: Tally()].add(outcome, set: sets[outcome.setID], proposed: proposed)
            }
        }
    }

    private static func direction(
        from base: RecordedExerciseTarget.Set, to proposed: RecordedExerciseTarget.Set
    ) -> Direction {
        let heavier = (proposed.weightKg ?? 0) > (base.weightKg ?? 0)
        return heavier || proposed.reps > base.reps ? .increase : .reduction
    }

    private static func action(_ raw: String) -> Action {
        switch raw {
        case RecommendationRecord.SetOutcome.applied: .applied
        case RecommendationRecord.SetOutcome.changed: .changed
        case RecommendationRecord.SetOutcome.dismissed: .dismissed
        case RecommendationRecord.SetOutcome.ignored: .ignored
        default: .unknown
        }
    }
}

extension PilotCounts.Tally {
    /// One set where the proposed change was applied; `set` is `nil` when it was not saved.
    fileprivate mutating func add(
        _ outcome: RecommendationRecord.SetOutcome, set: WorkoutSet?, proposed: RecordedExerciseTarget.Set
    ) {
        let dismissed = outcome.action == RecommendationRecord.SetOutcome.dismissed
        appliedSets += 1
        if dismissed || outcome.action == RecommendationRecord.SetOutcome.changed { overridden += 1 }
        // Saved workouts keep completed sets only.
        guard !dismissed, let set, Self.isSameLoad(set.weightKg, proposed.weightKg) else { return }
        followed += 1
        if let rpe = set.rpe, (0...10).contains(rpe) {
            rated += 1
            if rpe > proposed.targetRPE - 1, rpe <= proposed.targetRPE + 1 { withinBand += 1 }
            if rpe == 10 { exhausted += 1 }
        }
        if let reps = set.reps {
            withReps += 1
            if reps < proposed.reps { missedReps += 1 }
        }
    }

    private static func isSameLoad(_ lhs: Double?, _ rhs: Double?) -> Bool {
        guard let lhs, let rhs else { return lhs == rhs }
        return abs(lhs - rhs) < 0.001
    }
}
