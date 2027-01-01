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
        var missingMeasures: [ProspectiveInput.Measure: Int] = [:]
        var unavailable = 0
        var linkedWork = 0
        var overrides = 0
        var missingWork = 0
        var appliedSets = 0
        var appliedOffers = 0
        var followed = 0
        var rated = 0
        var withinBand = 0
        var exhausted = 0
        var withReps = 0
        var missedReps = 0
    }

    struct Offer {
        var decision: ProspectiveInput.Decision
        var day: Int
        var group: Group
    }

    var groups: [Group: Tally] = [:]
    var excluded = 0
    var withdrawn = 0
    var unmatchedFollowUps = 0
    var stopped = false
    var planOriginal: [Int: Int] = [:]
    var planCompleted: [Int: Int] = [:]
    var planRevised: [Int: Int] = [:]
    var planRevisedCompleted: [Int: Int] = [:]
    var planChanges: [String: Int] = [:]
    var hasPlan = false
    var adverseByWindow: [Int: Int] = [:]
    var adverseRecorded = false
    var stopWindow: Int?
    var stopReason = "unavailable"
    struct Stratum: Hashable {
        var routine: UUID
        var policy: PolicyRevision
        var direction: String
        var definition: String
        var window: Int
    }
    var routineOffers: [Stratum: [Bool: Int]] = [:]
    var routineTallies: [Stratum: [Bool: Tally]] = [:]
    var routineLinks: [UUID: (Stratum, Bool)] = [:]
    var recordedOrders: [Stratum: [String]] = [:]
    var ambiguousOrders = false
    var pairingControls: [UUID: [ProspectiveInput.PairingControl]] = [:]
    var preferenceChanges = 0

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
        if stopped, let reason = input.stopReason, ["withdrawal", "adverse"].contains(reason) {
            stopReason = reason
        }
        if stopped { stopWindow = (stop - start) / 14 + 1 }
        adverseRecorded = input.adverseReports != nil
        for report in input.adverseReports ?? [] {
            guard let day = Self.day(report.day), day >= start,
                day < end, day < stop || (day == stop && report.requiresStop)
            else { continue }
            let window = (day - start) / 14 + 1
            adverseByWindow[window, default: 0] += 1
            if report.requiresStop {
                guard input.stoppedOn != nil, day == stop else { throw Invalid.input }
                stopWindow = window
            }
        }
        addPlan(input.plan, start: start, stop: stop)
        pairingControls = Dictionary(grouping: input.pairingControls ?? [], by: \.id)
        let sources = Sources(backup)
        let eligible = addDecisions(input.decisions, start: start, stop: stop, sources: sources)
        addFollowUps(input.followUps, eligible: eligible, sources: sources, stop: stop)
    }

    private mutating func addDecisions(
        _ decisions: [ProspectiveInput.Decision], start: Int, stop: Int, sources: Sources
    ) -> [UUID: Offer] {
        var usedRecommendations: Set<UUID> = []
        var eligible: [UUID: Offer] = [:]
        let references = decisions.filter {
            guard $0.exposure == .nextSet, let day = Self.day($0.day) else { return false }
            return day >= start && day < stop
        }.compactMap(\.recommendationID)
        let referenceCounts = Dictionary(grouping: references, by: { $0 }).mapValues(\.count)
        for decision in decisions {
            if decision.exposure == .nextSet, let id = decision.recommendationID, referenceCounts[id] != 1 {
                excluded += 1
                continue
            }
            if let day = Self.day(decision.day), day >= start, day < stop,
                validWithdrawal(decision, day: day, sources: sources, used: &usedRecommendations) {
                withdrawn += 1
                continue
            }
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
            if decision.exposure == .nextSet, let record {
                if record.sets.first?.wasApplied == true { groups[group, default: Tally()].appliedOffers += 1 }
                addWork(record, group: group, sources: sources)
            }
            if decision.policy == nil { groups[group, default: Tally()].unknownPolicy += 1 }
        }
        addRoutineComparisons(eligible)
        return eligible
    }

    struct OrderedExposure {
        var id: UUID
        var stratum: Stratum
        var order: Int
        var automatic: Bool
        var preference: Bool?
    }

    private mutating func addRoutineComparisons(_ eligible: [UUID: Offer]) {
        var entries: [OrderedExposure] = []
        for offer in eligible.values {
            let decision = offer.decision
            guard decision.exposure == .nextSet, let routine = decision.routineID,
                let policy = decision.policy, let direction = offer.group.direction,
                let definition = decision.outcomeDefinition, !definition.isEmpty,
                let order = decision.order, let mode = offer.group.mode,
                mode == "manual" || mode == "automatic"
            else { continue }
            let automatic = mode == "automatic"
            let key = Stratum(routine: routine, policy: policy, direction: direction, definition: definition,
                              window: offer.group.window)
            entries.append(.init(id: decision.id, stratum: key, order: order, automatic: automatic,
                                 preference: decision.automaticPreference))
        }
        let byRoutine = Dictionary(grouping: entries, by: { $0.stratum.routine })
        for values in byRoutine.values {
            guard Set(values.map(\.order)).count == values.count else {
                ambiguousOrders = true
                continue
            }
            let ordered = values.sorted { $0.order < $1.order }
            var previous: Bool?
            for entry in ordered {
                let key = entry.stratum
                let order = entry.order
                let automatic = entry.automatic
                routineLinks[entry.id] = (key, automatic)
                if let offer = eligible[entry.id] {
                    for measure in expectedMeasures(offer) {
                        routineTallies[key, default: [:]][automatic, default: Tally()]
                            .missingMeasures[measure, default: 0] += 1
                    }
                }
                routineOffers[key, default: [:]][automatic, default: 0] += 1
                let mode = automatic ? "automatic" : "manual"
                recordedOrders[key, default: []].append("\(order) \(mode)")
                if let preference = entry.preference {
                    if let prior = previous, prior != preference { preferenceChanges += 1 }
                    previous = preference
                }
            }
        }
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

    private func validWithdrawal(
        _ decision: ProspectiveInput.Decision, day: Int, sources: Sources, used: inout Set<UUID>
    ) -> Bool {
        guard decision.exposure == .nextSet, decision.sport == .strength,
            let id = decision.recommendationID, let matches = sources.records[id], matches.count == 1,
            let record = matches.first, record.kind == RecommendationRecord.nextSetKind,
            record.policy == decision.policy, Self.utcDay(record.shownAt) == day,
            record.sets.first?.action == RecommendationRecord.SetOutcome.withdrawn
        else { return false }
        return used.insert(id).inserted
    }

    private mutating func addFollowUps(
        _ followUps: [ProspectiveInput.FollowUp], eligible: [UUID: Offer], sources: Sources, stop: Int
    ) {
        var measures: [UUID: Set<ProspectiveInput.Measure>] = [:]
        let candidates = followUps.filter { eligible[$0.decisionID]?.decision.policy == $0.policy }
        let byDecision = Dictionary(grouping: candidates, by: \.decisionID)
        let bySession = Dictionary(grouping: candidates, by: { $0.sessionID.lowercased() })
        let byComparison = Dictionary(grouping: candidates.compactMap { follow in
            follow.context.map { ($0.comparisonID, follow) }
        }, by: { $0.0 })
        for follow in followUps {
            let sameSession = (bySession[follow.sessionID.lowercased()] ?? []).allSatisfy {
                $0.decisionID == follow.decisionID && $0.context == follow.context
            }
            let sameComparison = (follow.context.flatMap { byComparison[$0.comparisonID] } ?? []).allSatisfy {
                $0.1.decisionID == follow.decisionID && $0.1.sessionID.lowercased() == follow.sessionID.lowercased()
            }
            guard byDecision[follow.decisionID]?.filter({ $0.measure == follow.measure }).count == 1,
                sameSession, sameComparison,
                let offer = eligible[follow.decisionID], let policy = offer.decision.policy,
                expectedMeasures(offer).contains(follow.measure),
                policy == follow.policy, follow.comparable, let day = Self.day(follow.day),
                day > offer.day || (day == offer.day && offer.decision.exposure == .nextSet), day < stop,
                !(measures[follow.decisionID] ?? []).contains(follow.measure),
                let context = follow.context, context.confirmed,
                validContext(context, offer: offer, sources: sources),
                context.nextSessionID == follow.sessionID, context.baselineSessionID != follow.sessionID,
                follow.measure != .recovery || sources.recoveryValid(context, sport: offer.decision.sport),
                follow.measure != .recovery || sources.recoveryObserved(context, by: day),
                let baselineDay = sources.sessionDay(context.baselineSessionID, sport: offer.decision.sport),
                baselineDay <= offer.day,
                let sourceDay = sources.sourceDay(follow, sport: offer.decision.sport),
                sources.isNext(context, sport: offer.decision.sport),
                occursAfterOffer(offer, session: context.nextSessionID, sourceDay: sourceDay, sources: sources),
                sourceDay <= day,
                let change = sources.observedChange(context, measure: follow.measure,
                                                    recordID: offer.decision.recommendationID)
            else {
                unmatchedFollowUps += 1
                continue
            }
            let group = offer.group
            groups[group, default: Tally()].matched[follow.measure, default: 0] += 1
            groups[group, default: Tally()].changes[follow.measure, default: [:]][change, default: 0] += 1
            if let (key, automatic) = routineLinks[follow.decisionID] {
                routineTallies[key, default: [:]][automatic, default: Tally()]
                    .changes[follow.measure, default: [:]][change, default: 0] += 1
                routineTallies[key, default: [:]][automatic, default: Tally()]
                    .missingMeasures[follow.measure, default: 0] -= 1
            }
            measures[follow.decisionID, default: []].insert(follow.measure)
        }
        addMissingMeasures(eligible, matchedMeasures: measures)
    }

    private mutating func addMissingMeasures(
        _ eligible: [UUID: Offer], matchedMeasures: [UUID: Set<ProspectiveInput.Measure>]
    ) {
        for (id, offer) in eligible {
            if matchedMeasures[id] == nil { groups[offer.group, default: Tally()].unavailable += 1 }
            let missing = expectedMeasures(offer).subtracting(matchedMeasures[id] ?? [])
            for measure in missing {
                groups[offer.group, default: Tally()].missingMeasures[measure, default: 0] += 1
            }
        }
    }

    private func expectedMeasures(_ offer: Offer) -> Set<ProspectiveInput.Measure> {
        let defaults: [ProspectiveInput.Measure] = offer.decision.sport == .strength
            ? [.strength, .strengthRPE] : [.running]
        return Set(offer.decision.measures ?? defaults)
    }

    private func occursAfterOffer(_ offer: Offer, session: String, sourceDay: Int, sources: Sources) -> Bool {
        guard offer.decision.exposure == .nextSet else { return sourceDay > offer.day }
        guard let id = offer.decision.recommendationID, let record = sources.records[id]?.first,
            let start = sources.sessionTime(session, sport: offer.decision.sport) else { return false }
        return start > record.shownAt
    }
}

extension ProspectiveCounts {
    private mutating func addWork(_ record: RecommendationRecord, group: Group, sources: Sources) {
        let sets = sources.owningSets(record)
        for outcome in record.sets where outcome.action != RecommendationRecord.SetOutcome.withdrawn {
            var group = group
            group.mode = String(describing: PilotCounts.Mode(outcome.mode))
            if outcome.wasApplied { groups[group, default: Tally()].appliedSets += 1 }
            if outcome.wasApplied && [RecommendationRecord.SetOutcome.changed,
                                      RecommendationRecord.SetOutcome.dismissed].contains(outcome.action) {
                groups[group, default: Tally()].overrides += 1
            }
            if sets[outcome.setID]?.count == 1, sets[outcome.setID]?.first?.completedAt != nil {
                groups[group, default: Tally()].linkedWork += 1
                if let set = sets[outcome.setID]?.first {
                    addFollowed(set, outcome: outcome, proposed: record.proposed, group: group)
                }
            } else {
                groups[group, default: Tally()].missingWork += 1
            }
        }
    }

    private mutating func addFollowed(
        _ set: WorkoutSet, outcome: RecommendationRecord.SetOutcome,
        proposed: RecordedExerciseTarget.Set?, group: Group
    ) {
        guard outcome.wasApplied, outcome.action != RecommendationRecord.SetOutcome.dismissed,
            let proposed, sameLoad(set.weightKg, proposed.weightKg)
        else { return }
        groups[group, default: Tally()].followed += 1
        if let rpe = set.rpe, (0...10).contains(rpe) {
            groups[group, default: Tally()].rated += 1
            if rpe > proposed.targetRPE - 1 && rpe <= proposed.targetRPE + 1 {
                groups[group, default: Tally()].withinBand += 1
            }
            if rpe == 10 { groups[group, default: Tally()].exhausted += 1 }
        }
        if let reps = set.reps {
            groups[group, default: Tally()].withReps += 1
            if reps < proposed.reps { groups[group, default: Tally()].missedReps += 1 }
        }
    }

    private func sameLoad(_ lhs: Double?, _ rhs: Double?) -> Bool {
        guard let lhs, let rhs else { return lhs == rhs }
        return abs(lhs - rhs) < 0.001
    }

    private func validContext(
        _ context: ProspectiveInput.Context, offer: Offer, sources: Sources
    ) -> Bool {
        guard context.decisionID == offer.decision.id,
            context.evidenceSessionID == context.nextSessionID,
            let time = context.evidenceTime,
            time == sources.sessionTime(context.nextSessionID, sport: offer.decision.sport)
        else { return false }
        switch offer.decision.exposure {
        case .block, .deload:
            // The backup does not retain verifiable block or accepted-deload identities.
            return false
        case .nextSet:
            guard let record = offer.decision.recommendationID else { return false }
            return sources.ownedExercise(record, sessionID: context.baselineSessionID) != nil
        case .pairing:
            guard let times = context.timestamps, times.count == 2, times[0] < times[1],
                let evidence = offer.decision.evidenceID, evidence == context.blockID
            else { return false }
            let other: TrainingDiscipline = offer.decision.sport == .strength ? .running : .strength
            guard let otherID = context.otherSessionID else { return false }
            guard times[1] == time, sources.sessionTime(otherID, sport: other) == times[0],
                let partnerEnd = sources.uniquePartner(otherID, sport: other, before: time),
                let controlID = context.pairingControlID, let matches = pairingControls[controlID],
                matches.count == 1, let control = matches.first, control.confirmed,
                control.decisionID == offer.decision.id, control.pairedSessionID == context.nextSessionID,
                control.secondSport == offer.decision.sport, let standalone = context.standaloneSessionID,
                standalone == control.standaloneSessionID, standalone == context.baselineSessionID,
                let demand = context.legDemand, !demand.isEmpty, demand == control.legDemand,
                let runType = context.runType, !runType.isEmpty, runType == control.runType,
                let interval = context.intervalSeconds, interval == time.timeIntervalSince(partnerEnd)
            else { return false }
            let secondSport: TrainingDiscipline = offer.decision.sport
            guard let controlTime = sources.sessionTime(standalone, sport: secondSport),
                let controlEnd = sources.sessionEnd(standalone, sport: secondSport)
            else { return false }
            return !sources.hasActivity(other, from: controlTime.addingTimeInterval(-48 * 3600), through: controlEnd)
        default: return true
        }
    }

    private mutating func addPlan(_ plan: [ProspectiveInput.PlanSession]?, start: Int, stop: Int) {
        guard let plan, Set(plan.map(\.id)).count == plan.count else { return }
        let allowed = ["cancelled", "added", "rescheduled", "unchanged"]
        guard plan.allSatisfy({ item in
            Self.day(item.originalDay) != nil && allowed.contains(item.change ?? "")
                && (item.change != "rescheduled" || item.revisedDay.flatMap(Self.day) != nil)
        })
        else { return }
        hasPlan = true
        for item in plan {
            guard let original = Self.day(item.originalDay) else { continue }
            let revised = item.revisedDay.flatMap(Self.day)
            if item.change == "rescheduled" && revised == nil { continue }
            let completed = item.completedDay.flatMap(Self.day)
            let originalWindow = original >= start && original < stop ? (original - start) / 14 + 1 : nil
            let revisedDay = revised ?? original
            let revisedWindow = revisedDay >= start && revisedDay < stop ? (revisedDay - start) / 14 + 1 : nil
            addOriginal(item, window: originalWindow, completed: completed, start: start, stop: stop)
            addRevised(item, window: revisedWindow, completed: completed, start: start, stop: stop)
        }
    }

    private mutating func addOriginal(
        _ item: ProspectiveInput.PlanSession, window: Int?, completed: Int?, start: Int, stop: Int
    ) {
        guard let window else { return }
        if item.change != "added" { planOriginal[window, default: 0] += 1 }
        if let completed, completed >= start, completed < stop,
            item.change != "added", item.change != "cancelled" {
            planCompleted[window, default: 0] += 1
        }
        if item.change != "unchanged" { planChanges[item.change ?? "", default: 0] += 1 }
    }

    private mutating func addRevised(
        _ item: ProspectiveInput.PlanSession, window: Int?, completed: Int?, start: Int, stop: Int
    ) {
        guard let window, item.change != "cancelled" else { return }
        planRevised[window, default: 0] += 1
        if let completed, completed >= start, completed < stop {
            planRevisedCompleted[window, default: 0] += 1
        }
    }

    private static func response(_ action: String) -> ProspectiveInput.Response {
        switch action {
        case RecommendationRecord.SetOutcome.applied: .accepted
        case RecommendationRecord.SetOutcome.changed: .overridden
        case RecommendationRecord.SetOutcome.dismissed: .declined
        case RecommendationRecord.SetOutcome.ignored: .ignored
        default: .unknown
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

    static func utcDay(_ date: Date) -> Int {
        Int(floor(date.timeIntervalSince1970 / 86_400))
    }
}
