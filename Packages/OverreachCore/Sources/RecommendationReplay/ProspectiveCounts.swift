import Domain
import Foundation

/// Aggregate-only prospective observations. Dates and identities never enter the rendered report.
struct ProspectiveCounts {
    struct Group: Hashable {
        var policy: PolicyRevision?
        var sport: TrainingDiscipline
        var exposure: ProspectiveInput.Exposure
        var window: Int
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
            let group = Group(
                policy: decision.policy, sport: decision.sport, exposure: decision.exposure,
                window: (day - start) / 14 + 1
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
            let action = record.sets.first?.action, action != RecommendationRecord.SetOutcome.withdrawn,
            Self.response(action) == decision.response, Self.utcDay(record.shownAt) == day
        else { return false }
        return used.insert(id).inserted
    }

    private mutating func addFollowUps(
        _ followUps: [ProspectiveInput.FollowUp], eligible: [UUID: Offer], sources: Sources, stop: Int
    ) {
        var matched: Set<UUID> = []
        var measures: [UUID: Set<ProspectiveInput.Measure>] = [:]
        for follow in followUps {
            guard let offer = eligible[follow.decisionID], let policy = offer.decision.policy,
                policy == follow.policy, follow.comparable, let day = Self.day(follow.day),
                day > offer.day, day < stop,
                !(measures[follow.decisionID] ?? []).contains(follow.measure),
                let sourceDay = sources.sourceDay(follow, sport: offer.decision.sport),
                sourceDay > offer.day, sourceDay <= day
            else {
                unmatchedFollowUps += 1
                continue
            }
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
