import Domain
import Foundation

/// Aggregate-only prospective observations. Dates and identities never enter the rendered report.
struct ProspectiveCounts {
    struct Group: Hashable {
        var policy: PolicyRevision?
        var sport: TrainingDiscipline
        var exposure: ProspectiveInput.Exposure
        var window: Int
        var mode: String?
        var direction: String?
    }

    struct Tally {
        var responses: [ProspectiveInput.Response: Int] = [:]
        var unknownPolicy = 0
        var matched: [ProspectiveInput.Measure: Int] = [:]
        var changes: [ProspectiveInput.Measure: [ProspectiveInput.Change: Int]] = [:]
        var missingChange: [ProspectiveInput.Measure: Int] = [:]
        var unavailable = 0
    }

    struct Offer {
        var decision: ProspectiveInput.Decision
        var day: Int
        var group: Group
    }

    struct Sources {
        var records: [UUID: [RecommendationRecord]]
        var sessions: [String: [StrengthSession]]
        var runs: [String: [RunActivity]]

        init(_ backup: BackupDocument) {
            let logs = backup.sessions.compactMap(\.recommendationLog)
                .filter { $0.version <= RecommendationLog.currentVersion }
            records = Dictionary(grouping: logs.flatMap(\.records), by: \.id)
            sessions = Dictionary(grouping: backup.sessions, by: { $0.id.uuidString.lowercased() })
            runs = Dictionary(grouping: backup.garmin?.runs ?? [], by: \.id)
        }

        func sessionDay(_ id: String, sport: TrainingDiscipline) -> Int? {
            let follow = ProspectiveInput.FollowUp(
                decisionID: UUID(), policy: .init(family: "", revision: 0),
                measure: sport == .strength ? .strength : .running,
                day: "", sessionID: id, comparable: true
            )
            return sourceDay(follow, sport: sport)
        }

        func isNext(_ context: ProspectiveInput.Context, sport: TrainingDiscipline) -> Bool {
            guard let baseline = sessionDay(context.baselineSessionID, sport: sport),
                let next = sessionDay(context.nextSessionID, sport: sport), next > baseline
            else { return false }
            let days: [Int]
            if sport == .strength {
                days = sessions.values.flatMap { $0 }.map { ProspectiveCounts.utcDay($0.startedAt) }
            } else {
                days = runs.values.flatMap { $0 }.map { ProspectiveCounts.utcDay($0.startedAt) }
            }
            return !days.contains { $0 > baseline && $0 < next }
        }

        func sourceDay(_ follow: ProspectiveInput.FollowUp, sport: TrainingDiscipline) -> Int? {
            if follow.measure == .strength && sport != .strength { return nil }
            if follow.measure == .running && sport != .running { return nil }
            if sport == .strength {
                let matches = sessions[follow.sessionID.lowercased()] ?? []
                guard matches.count == 1, let session = matches.first, session.endedAt != nil else { return nil }
                return ProspectiveCounts.utcDay(session.startedAt)
            }
            let matches = runs[follow.sessionID] ?? []
            guard matches.count == 1, let run = matches.first, run.durationSeconds > 0 else { return nil }
            return ProspectiveCounts.utcDay(run.startedAt)
        }
    }

    var groups: [Group: Tally] = [:]
    var excluded = 0
    var unmatchedFollowUps = 0
    var stopped = false
    var planOriginal: [Int: Int] = [:]
    var planCompleted: [Int: Int] = [:]
    var planRevised: [Int: Int] = [:]
    var planRevisedCompleted: [Int: Int] = [:]
    var planChanges: [String: Int] = [:]
    var hasPlan = false

    enum Invalid: Error { case input }

    init(input: ProspectiveInput, backup: BackupDocument) throws {
        guard input.consent, let start = Self.day(input.start) else { throw Invalid.input }
        let end = start + 28
        let stop: Int
        if let value = input.stoppedOn {
            guard let day = Self.day(value), day >= start, day <= end else { throw Invalid.input }
            stop = day
            stopped = day < end
        } else {
            stop = end
        }
        let ids = input.decisions.map(\.id)
        guard Set(ids).count == ids.count else { throw Invalid.input }
        addPlan(input.plan, start: start, stop: stop)
        let sources = Sources(backup)
        var usedRecommendations: Set<UUID> = []
        var eligible: [UUID: Offer] = [:]
        for decision in input.decisions {
            guard let day = Self.day(decision.day), day >= start, day < stop,
                valid(decision, day: day, sources: sources, used: &usedRecommendations)
            else {
                excluded += 1
                continue
            }
            let record = decision.recommendationID.flatMap { sources.records[$0]?.first }
            let mode = decision.exposure == .nextSet ? record?.sets.first.map { outcome in
                PilotCounts.Mode(outcome.mode)
            } : nil
            let direction = record.flatMap { record -> String? in
                guard decision.exposure == .nextSet, let proposed = record.proposed else { return nil }
                let heavier = (proposed.weightKg ?? 0) > (record.base.weightKg ?? 0)
                return heavier || proposed.reps > record.base.reps ? "increase" : "reduction"
            }
            let group = Group(
                policy: decision.policy, sport: decision.sport, exposure: decision.exposure,
                window: (day - start) / 14 + 1, mode: mode.map { String(describing: $0) }, direction: direction
            )
            eligible[decision.id] = Offer(decision: decision, day: day, group: group)
            groups[group, default: Tally()].responses[decision.response, default: 0] += 1
            if decision.policy == nil { groups[group, default: Tally()].unknownPolicy += 1 }
        }
        addFollowUps(input.followUps, eligible: eligible, sources: sources, stop: stop)
    }

    private func valid(
        _ decision: ProspectiveInput.Decision, day: Int, sources: Sources, used: inout Set<UUID>
    ) -> Bool {
        guard decision.exposure == .nextSet else { return true }
        guard decision.sport == .strength, let id = decision.recommendationID,
            let matches = sources.records[id], matches.count == 1, let record = matches.first,
            record.kind == RecommendationRecord.nextSetKind, record.policy == decision.policy,
            let proposed = record.proposed, proposed != record.base,
            let action = record.sets.first?.action, action != RecommendationRecord.SetOutcome.withdrawn,
            Self.response(action) == decision.response, Self.utcDay(record.shownAt) == day
        else { return false }
        return used.insert(id).inserted
    }

    private mutating func addFollowUps(
        _ followUps: [ProspectiveInput.FollowUp], eligible: [UUID: Offer], sources: Sources, stop: Int
    ) {
        var matched: Set<UUID> = []
        var usedSessions: Set<String> = []
        var usedComparisons: Set<UUID> = []
        var measures: [UUID: Set<ProspectiveInput.Measure>] = [:]
        for follow in followUps {
            guard let offer = eligible[follow.decisionID], let policy = offer.decision.policy,
                policy == follow.policy, follow.comparable, let day = Self.day(follow.day),
                day > offer.day, day < stop,
                !(measures[follow.decisionID] ?? []).contains(follow.measure),
                let context = follow.context, context.confirmed,
                !usedSessions.contains(follow.sessionID.lowercased()), !usedComparisons.contains(context.comparisonID),
                validContext(context, exposure: offer.decision.exposure),
                context.nextSessionID == follow.sessionID, context.baselineSessionID != follow.sessionID,
                follow.measure != .recovery,
                let baselineDay = sources.sessionDay(context.baselineSessionID, sport: offer.decision.sport),
                baselineDay <= offer.day,
                let sourceDay = sources.sourceDay(follow, sport: offer.decision.sport),
                sources.isNext(context, sport: offer.decision.sport),
                sourceDay > offer.day, sourceDay <= day
            else {
                unmatchedFollowUps += 1
                continue
            }
            usedSessions.insert(follow.sessionID.lowercased())
            usedComparisons.insert(context.comparisonID)
            let group = offer.group
            groups[group, default: Tally()].matched[follow.measure, default: 0] += 1
            if let change = follow.change {
                groups[group, default: Tally()].changes[follow.measure, default: [:]][change, default: 0] += 1
            } else {
                groups[group, default: Tally()].missingChange[follow.measure, default: 0] += 1
            }
            matched.insert(follow.decisionID)
            measures[follow.decisionID, default: []].insert(follow.measure)
        }
        for (id, offer) in eligible where !matched.contains(id) {
            groups[offer.group, default: Tally()].unavailable += 1
        }
    }

    private func validContext(_ context: ProspectiveInput.Context, exposure: ProspectiveInput.Exposure) -> Bool {
        switch exposure {
        case .block: return context.blockID != nil
        case .deload: return context.deloadAccepted == true
        case .pairing:
            guard let times = context.timestamps, times.count == 2 else { return false }
            return times[0] < times[1]
        default: return true
        }
    }

    private mutating func addPlan(_ plan: [ProspectiveInput.PlanSession]?, start: Int, stop: Int) {
        guard let plan, Set(plan.map(\.id)).count == plan.count else { return }
        let allowed = ["cancelled", "added", "rescheduled", "unchanged"]
        guard plan.allSatisfy({ Self.day($0.originalDay) != nil && allowed.contains($0.change ?? "") })
        else { return }
        hasPlan = true
        for item in plan {
            guard let original = Self.day(item.originalDay), original >= start, original < stop else { continue }
            let window = (original - start) / 14 + 1
            if item.change != "added" { planOriginal[window, default: 0] += 1 }
            let completed = item.completedDay.flatMap(Self.day)
            if let completed, completed >= start, completed < stop {
                if item.change != "added" && item.change != "cancelled" {
                    planCompleted[window, default: 0] += 1
                }
            }
            if item.change != "unchanged" { planChanges[item.change ?? "", default: 0] += 1 }
            let revised = item.revisedDay.flatMap(Self.day) ?? original
            if item.change != "cancelled", revised >= start, revised < stop {
                let revisedWindow = (revised - start) / 14 + 1
                planRevised[revisedWindow, default: 0] += 1
                if let completed, completed >= start, completed < stop {
                    planRevisedCompleted[revisedWindow, default: 0] += 1
                }
            }
        }
    }

    private static func response(_ action: String) -> ProspectiveInput.Response {
        switch action {
        case RecommendationRecord.SetOutcome.applied: .accepted
        case RecommendationRecord.SetOutcome.changed: .overridden
        case RecommendationRecord.SetOutcome.dismissed: .declined
        default: .unobserved
        }
    }

    /// Integer UTC calendar days make the protocol independent of the computer's time zone.
    private static func day(_ text: String) -> Int? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
            let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
            (1900...9999).contains(year), let zone = TimeZone(secondsFromGMT: 0)
        else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: components) else { return nil }
        let actual = calendar.dateComponents([.year, .month, .day], from: date)
        guard actual.year == year, actual.month == month, actual.day == day else { return nil }
        return utcDay(date)
    }

    private static func utcDay(_ date: Date) -> Int {
        Int(floor(date.timeIntervalSince1970 / 86_400))
    }
}
