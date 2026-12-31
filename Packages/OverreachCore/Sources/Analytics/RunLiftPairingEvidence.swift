import Domain
import Foundation

/// What speaks against reading a pairing as tolerated: symptoms, sessions that fell short and sessions that could
/// not be compared, so that leaving a bad day out of the differences never makes a pairing look better.
extension RunLiftPairingComparison {
    struct Tally {
        let matched: Matched
        let symptomatic: [SymptomReport]
        let excluded: [Exclusion: Int]
        let shortOfPrescription: Int

        /// Any unmatched session counts, also one left over because no session done alone was still free. A
        /// future consumer must tell that apart from a session that could not be matched because it went badly.
        var concerns: Bool {
            // A first recording of a route says nothing about how the session went.
            !symptomatic.isEmpty || matched.unmatched > 0 || shortOfPrescription > 0
                || excluded.keys.contains { $0 != .run(.unfamiliar) }
        }
    }

    static func isContradicted(
        _ group: Group, tallies: [Group: Tally], missing: [MissingInterval], unplaced: [SymptomReport]
    ) -> Bool {
        let sameSpacing = tallies.contains { other, tally in
            other.interval == group.interval && other.sameDay == group.sameDay
                && related(group.kind, other.kind) && tally.concerns
        }
        return sameSpacing || missing.contains { related(group.kind, $0.kind) }
            || unplaced.contains { related(group.kind.outcome, $0.outcome) }
    }

    /// The leg demand of a measured lift follows its prescription, so a lowered one must still count against the
    /// pairing it came from.
    private static func related(_ group: Kind, _ other: Kind) -> Bool {
        group.order == other.order && group.runType == other.runType && related(group.outcome, other.outcome)
            && (group.order == .runThenLift || group.legDemand == other.legDemand)
    }

    /// A run whose protocol was not named may be any protocol.
    private static func related(_ outcome: Outcome, _ other: Outcome) -> Bool {
        if case .run = outcome, case .run(protocolName: nil) = other { return true }
        return outcome == other
    }

    static func shortCount(_ items: [Item]) -> Int {
        items.filter { item in
            if case let .lift(candidate) = item.measure { candidate.fellShort } else { false }
        }.count
    }

    /// The sets as planned before the workout. Effort during it can lower the later ones, which would otherwise
    /// make a bad day look like a different prescription.
    static func prescription(_ target: RecordedExerciseTarget) -> [RecordedExerciseTarget.Set] {
        target.startingSets ?? target.sets
    }

    /// The first set is compared directly; this covers the ones after it.
    static func fellShort(_ sets: [WorkoutSet], of prescribed: [RecordedExerciseTarget.Set]) -> Bool {
        let performed = sets.filter(\.isWorking)
        guard performed.count >= prescribed.count else { return true }
        return zip(performed, prescribed).dropFirst().contains { set, target in
            (set.reps ?? 0) < target.reps || (set.weightKg ?? 0) < (target.weightKg ?? 0) - 0.001
        }
    }

    /// Check-ins from the day of the first session to the day after the measured one, and pain reports of the
    /// pairing's runs, from any source, or of any run in those days.
    static func symptoms(
        _ target: Target, placed: Placed, history: History, cutoff: Date, calendar: Calendar
    ) -> Set<Symptom> {
        let from = placed.firstStartedAt ?? target.startedAt
        let day = CalendarDay(target.startedAt, calendar: calendar)
        let first = CalendarDay(from, calendar: calendar)
        let last = min(day.adding(days: 1, calendar: calendar), CalendarDay(cutoff, calendar: calendar))
        var found: Set<Symptom> = []
        for checkIn in history.checkIns where checkIn.day >= first && checkIn.day <= last {
            found.formUnion(symptoms(in: checkIn))
        }
        let painful = history.painReports.filter { report in
            report.reportsPain && report.startedAt <= cutoff
        }
        if painful.contains(where: { report in
            placed.runs.contains(where: report.matches)
                || (report.startedAt >= from && CalendarDay(report.startedAt, calendar: calendar) <= last)
        }) {
            found.insert(.pain)
        }
        return found
    }

    private static func symptoms(in checkIn: CheckIn) -> Set<Symptom> {
        var found: Set<Symptom> = []
        if checkIn.isSick { found.insert(.illness) }
        if checkIn.exerciseWarningSigns == true { found.insert(.warningSigns) }
        if checkIn.localizedPain != nil { found.insert(.pain) }
        if checkIn.legResponse == .limited || checkIn.legResponse == .heavy { found.insert(.heavyOrLimitedLegs) }
        if let sore = checkIn.soreness, sore >= RunCarryover.Settings().soreness { found.insert(.soreness) }
        if checkIn.context?.answer == .yes {
            switch checkIn.context?.question {
            case .symptoms: found.insert(.illness)
            case .runningPain: found.insert(.pain)
            case .fatigue: found.insert(.fatigue)
            case .stress, nil: break
            }
        }
        return found
    }
}
