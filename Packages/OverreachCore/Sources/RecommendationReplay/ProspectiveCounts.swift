import Foundation
import Domain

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
        let records = backup.sessions.compactMap(\.recommendationLog)
            .filter { $0.version <= RecommendationLog.currentVersion }.flatMap(\.records)
        let recordMap = Dictionary(grouping: records, by: \.id)
        let sessions = Dictionary(grouping: backup.sessions, by: { $0.id.uuidString.lowercased() })
        let runs = Dictionary(grouping: backup.garmin?.runs ?? [], by: \.id)
        var usedRecommendations: Set<UUID> = []
        var eligible: [UUID: (ProspectiveInput.Decision, Int, Group)] = [:]
        for decision in input.decisions {
            guard let day = Self.day(decision.day), day >= start, day < stop else {
                excluded += 1
                continue
            }
            if decision.exposure == .nextSet {
                guard decision.sport == .strength, let id = decision.recommendationID, let matches = recordMap[id], matches.count == 1,
                    let record = matches.first, record.kind == RecommendationRecord.nextSetKind,
                    record.policy == decision.policy, !record.sets.isEmpty,
                    let action = record.sets.first?.action, action != RecommendationRecord.SetOutcome.withdrawn,
                    Self.response(action) == decision.response, Self.utcDay(record.shownAt) == day,
                    usedRecommendations.insert(id).inserted
                else {
                    excluded += 1
                    continue
                }
            }
            let group = Group(policy: decision.policy, sport: decision.sport, exposure: decision.exposure, window: (day - start) / 14 + 1)
            eligible[decision.id] = (decision, day, group)
            groups[group, default: Tally()].responses[decision.response, default: 0] += 1
            if decision.policy == nil { groups[group, default: Tally()].unknownPolicy += 1 }
        }
        var matched: Set<UUID> = []
        var matchedMeasures: [UUID: Set<ProspectiveInput.Measure>] = [:]
        for follow in input.followUps {
            guard let (decision, day, _) = eligible[follow.decisionID], let policy = decision.policy,
                policy == follow.policy, follow.comparable, let followDay = Self.day(follow.day),
                followDay > day, followDay < stop, !(matchedMeasures[decision.id] ?? []).contains(follow.measure)
            else {
                unmatchedFollowUps += 1
                continue
            }
            let key = follow.sessionID.lowercased()
            let sourceDay: Int?
            switch follow.measure {
            case .strength:
                let matches = sessions[key] ?? []
                sourceDay = decision.sport == .strength && matches.count == 1
                    ? matches.first.flatMap { $0.endedAt == nil ? nil : Self.utcDay($0.startedAt) } : nil
            case .running:
                let matches = runs[follow.sessionID] ?? []
                sourceDay = decision.sport == .running && matches.count == 1
                    ? matches.first.flatMap { $0.durationSeconds > 0 ? Self.utcDay($0.startedAt) : nil } : nil
            case .recovery:
                // The linked session identifies the bout; paired same-device nights are attested locally.
                if decision.sport == .strength {
                    let matches = sessions[key] ?? []
                    sourceDay = matches.count == 1
                        ? matches.first.flatMap { $0.endedAt == nil ? nil : Self.utcDay($0.startedAt) } : nil
                } else {
                    let matches = runs[follow.sessionID] ?? []
                    sourceDay = matches.count == 1
                        ? matches.first.flatMap { $0.durationSeconds > 0 ? Self.utcDay($0.startedAt) : nil } : nil
                }
            }
            guard let sourceDay, sourceDay > day, sourceDay <= followDay else {
                unmatchedFollowUps += 1
                continue
            }
            let group = Group(policy: decision.policy, sport: decision.sport, exposure: decision.exposure, window: (day - start) / 14 + 1)
            groups[group, default: Tally()].matched[follow.measure, default: 0] += 1
            if let change = follow.change {
                groups[group, default: Tally()].changes[follow.measure, default: [:]][change, default: 0] += 1
            } else {
                groups[group, default: Tally()].missingChange[follow.measure, default: 0] += 1
            }
            matched.insert(decision.id)
            matchedMeasures[decision.id, default: []].insert(follow.measure)
        }
        for (id, (_, _, group)) in eligible where !matched.contains(id) {
            groups[group, default: Tally()].unavailable += 1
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
            (1900...9999).contains(year)
        else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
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
