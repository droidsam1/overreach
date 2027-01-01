import Domain
import Foundation

extension ProspectiveCounts {
    func candidate(
        _ follow: ProspectiveInput.FollowUp, eligible: [UUID: Offer], sources: Sources, stop: Int
    ) -> Bool {
        guard follow.comparable, let offer = eligible[follow.decisionID], offer.decision.policy == follow.policy,
            expectedMeasures(offer).contains(follow.measure), let context = follow.context, context.confirmed,
            context.nextSessionID == follow.sessionID, context.baselineSessionID != follow.sessionID,
            let day = Self.day(follow.day), day >= offer.day, day < stop,
            let end = sources.sessionEnd(follow.sessionID, sport: offer.decision.sport), Self.utcDay(end) <= day,
            validContext(context, offer: offer, sources: sources),
            follow.measure != .recovery || sources.recoveryValid(context, sport: offer.decision.sport),
            follow.measure != .recovery || sources.recoveryObserved(context, by: day),
            let baseline = sources.sessionDay(context.baselineSessionID, sport: offer.decision.sport),
            baseline <= offer.day,
            let sourceDay = sources.sourceDay(follow, sport: offer.decision.sport),
            sources.isNext(context, sport: offer.decision.sport),
            occursAfterOffer(offer, session: context.nextSessionID, sourceDay: sourceDay, sources: sources),
            sources.observedChange(context, measure: follow.measure, recordID: offer.decision.recommendationID) != nil
        else { return false }
        return true
    }

    mutating func recordRoutineChange(_ follow: ProspectiveInput.FollowUp, change: ProspectiveInput.Change) {
        guard let (key, automatic) = routineLinks[follow.decisionID] else { return }
        routineTallies[key, default: [:]][automatic, default: Tally()]
            .changes[follow.measure, default: [:]][change, default: 0] += 1
        routineTallies[key, default: [:]][automatic, default: Tally()]
            .missingMeasures[follow.measure, default: 0] -= 1
    }

    func uniqueRecovery(_ follow: ProspectiveInput.FollowUp, candidates: [ProspectiveInput.FollowUp]) -> Bool {
        guard follow.measure == .recovery else { return true }
        return !candidates.contains {
            $0.measure == .recovery && $0.decisionID != follow.decisionID
                && $0.context?.secondNightID == follow.context?.secondNightID
        }
    }

    func occursAfterOffer(_ offer: Offer, session: String, sourceDay: Int, sources: Sources) -> Bool {
        if offer.decision.exposure != .nextSet && sourceDay > offer.day { return true }
        let shown = offer.decision.exposure == .nextSet
            ? offer.decision.recommendationID.flatMap { sources.records[$0]?.first?.shownAt } : offer.decision.shownAt
        guard let shown, Self.utcDay(shown) == offer.day,
            let start = sources.sessionTime(session, sport: offer.decision.sport) else { return false }
        return start > shown
    }

    func compatibleComparisons(
        _ lhs: ProspectiveInput.FollowUp, _ rhs: ProspectiveInput.FollowUp,
        eligible: [UUID: Offer], sources: Sources
    ) -> Bool {
        guard let left = lhs.context, let right = rhs.context else { return false }
        if lhs.decisionID == rhs.decisionID {
            return left.comparisonID == right.comparisonID && left.baselineSessionID == right.baselineSessionID
                && left.nextSessionID == right.nextSessionID && left.evidenceTime == right.evidenceTime
        }
        guard let first = eligible[lhs.decisionID], let second = eligible[rhs.decisionID],
            first.decision.exposure == .nextSet, second.decision.exposure == .nextSet,
            let firstID = first.decision.recommendationID, let secondID = second.decision.recommendationID,
            let firstBase = lhs.context?.baselineSessionID, let secondBase = rhs.context?.baselineSessionID,
            let firstExercise = sources.ownedExercise(firstID, sessionID: firstBase),
            let secondExercise = sources.ownedExercise(secondID, sessionID: secondBase)
        else { return false }
        return firstExercise != secondExercise
    }

    mutating func addWork(_ record: RecommendationRecord, group: Group, sources: Sources, stop: Int) {
        let sets = sources.owningSets(record)
        for outcome in record.sets where outcome.action != RecommendationRecord.SetOutcome.withdrawn {
            var group = group
            group.mode = String(describing: PilotCounts.Mode(outcome.mode))
            if outcome.wasApplied { groups[group, default: Tally()].appliedSets += 1 }
            if outcome.wasApplied && [RecommendationRecord.SetOutcome.changed,
                                      RecommendationRecord.SetOutcome.dismissed].contains(outcome.action) {
                groups[group, default: Tally()].overrides += 1
            }
            if sets[outcome.setID]?.count == 1, let completed = sets[outcome.setID]?.first?.completedAt,
                completed >= record.shownAt, Self.utcDay(completed) < stop {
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

    func validContext(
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

    mutating func addPlan(_ plan: [ProspectiveInput.PlanSession]?, start: Int, stop: Int) {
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

    static func response(_ action: String) -> ProspectiveInput.Response {
        switch action {
        case RecommendationRecord.SetOutcome.applied: .accepted
        case RecommendationRecord.SetOutcome.changed: .overridden
        case RecommendationRecord.SetOutcome.dismissed: .declined
        case RecommendationRecord.SetOutcome.ignored: .ignored
        default: .unknown
        }
    }

    /// Integer UTC calendar days make the protocol independent of the computer's time zone.
    static func day(_ text: String) -> Int? {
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
