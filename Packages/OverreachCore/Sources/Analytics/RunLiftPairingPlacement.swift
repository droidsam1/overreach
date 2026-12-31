import Domain
import Foundation

extension RunLiftPairingComparison {
    /// Where a second session sits relative to the other discipline.
    enum Placement {
        case alone
        case paired(Group)
        case missingInterval(Kind)
        case excluded(Exclusion)
    }

    /// The session being measured.
    struct Target {
        let id: String
        let startedAt: Date
        let outcome: Outcome
    }

    /// A placement with what was recorded before the measured session, to read its symptoms from.
    struct Placed {
        let placement: Placement
        /// Start of the earliest session before it.
        let firstStartedAt: Date?
        /// The runs of the pairing.
        let runs: [RunActivity]
    }

    /// A session of the other discipline that can be the first of a pairing.
    private struct Partner {
        let startedAt: Date
        let endedAt: Date?
        let legDemand: ConcurrentFatigue.LegDemand
        let runType: RunType
    }

    static func place(_ lift: Lift, _ target: Target, history: History, calendar: Calendar) -> Placed {
        let runs = RunDeduplication.removingDuplicates(history.runs)
            .filter { precedes($0.startedAt, earliestEnd(of: $0), target.startedAt) }
        let partners = runs.map { run in
            Partner(startedAt: run.startedAt, endedAt: end(of: run), legDemand: .none,
                    runType: firstRunType(run, history: history))
        }
        let placement = place(target, partners: partners, history: history, calendar: calendar) { partner in
            Kind(order: .runThenLift, legDemand: plannedDemand(lift.session, lowerBody: history.lowerBody),
                 runType: partner.runType, outcome: target.outcome)
        }
        return Placed(placement: placement, firstStartedAt: partners.map(\.startedAt).min(), runs: runs)
    }

    static func place(_ run: RunActivity, _ target: Target, history: History, calendar: Calendar) -> Placed {
        let partners = history.strength.filter { precedes($0.startedAt, $0.endedAt, target.startedAt) }.map { lift in
            Partner(startedAt: lift.startedAt, endedAt: lift.endedAt,
                    legDemand: ConcurrentFatigue.legDemand(of: lift, lowerBody: history.lowerBody),
                    runType: .unknown)
        }
        let type = firstRunType(run, history: history)
        let placement = place(target, partners: partners, history: history, calendar: calendar) { partner in
            Kind(order: .liftThenRun, legDemand: partner.legDemand, runType: type, outcome: target.outcome)
        }
        return Placed(placement: placement, firstStartedAt: partners.map(\.startedAt).min(), runs: [run])
    }

    private static func place(
        _ target: Target, partners: [Partner], history: History, calendar: Calendar,
        kind: (Partner) -> Kind
    ) -> Placement {
        guard partners.count < 2 else { return .excluded(.competing) }
        // A single recorded session is only the one before when nothing else can be missing.
        let windowStart = target.startedAt.addingTimeInterval(-RunCarryover.recentWindow)
        guard let covered = history.coveredSince, covered <= windowStart else { return .excluded(.coverage) }
        guard let partner = partners.first else { return .alone }
        let value = kind(partner)
        guard let end = partner.endedAt, end >= partner.startedAt, end <= target.startedAt else {
            return .missingInterval(value)
        }
        let hours = target.startedAt.timeIntervalSince(end) / 3_600
        let interval: Interval = if hours < ConcurrentFatigue.Settings().sameDayGapHours {
            .underThreeHours
        } else if hours < RunCarryover.Settings().closeHours {
            .threeToTwentyFourHours
        } else {
            .oneToTwoDays
        }
        let sameDay = CalendarDay(partner.startedAt, calendar: calendar)
            == CalendarDay(target.startedAt, calendar: calendar)
        return .paired(Group(kind: value, interval: interval, sameDay: sameDay))
    }

    /// Started first, and ended (or, without an end, started) within the recent window.
    private static func precedes(_ start: Date, _ end: Date?, _ target: Date) -> Bool {
        start < target && target.timeIntervalSince(end ?? start) <= RunCarryover.recentWindow
    }

    /// Unknown without the elapsed time: the duration may leave out pauses and would overstate the gap.
    private static func end(of run: RunActivity) -> Date? {
        guard let seconds = run.elapsedSeconds, seconds.isFinite, seconds > 0 else { return nil }
        return run.startedAt.addingTimeInterval(seconds)
    }

    /// A lower bound, enough to tell whether a run is inside the recent window.
    private static func earliestEnd(of run: RunActivity) -> Date? {
        let seconds = run.elapsedSeconds ?? run.durationSeconds
        return seconds.isFinite && seconds > 0 ? run.startedAt.addingTimeInterval(seconds) : nil
    }

    private static func purposeType(_ purpose: PlannedRun.Purpose?) -> RunType {
        guard let purpose, purpose != .rest else { return .unknown }
        return ConcurrentFatigue.isHard(purpose) ? .hard : .easy
    }

    /// Symptoms stay out of the run type: the check-in and pain report are deliberately not passed on.
    private static func firstRunType(_ run: RunActivity, history: History) -> RunType {
        let purpose = history.purposes[run.id]
        let assessment = RunCarryover.assessment(
            run: run, recentRuns: history.runs, checkIn: nil, nextSessionStart: nil, tag: purpose,
            historyCoveredSince: history.coveredSince
        )
        if assessment.reasons.contains(.hard) || purposeType(purpose) == .hard { return .hard }
        let measured = run.aerobicTrainingEffect != nil || run.anaerobicTrainingEffect != nil
        return purposeType(purpose) == .easy || (assessment.level == .light && measured) ? .easy : .unknown
    }

    /// Leg demand of the lift being measured, from its prescription, so that falling short or finding it harder
    /// does not move it to another group.
    private static func plannedDemand(
        _ session: StrengthSession, lowerBody: Set<UUID>
    ) -> ConcurrentFatigue.LegDemand {
        var planned = session
        for entry in planned.entries.indices {
            guard let target = planned.entries[entry].targetForReview else { continue }
            let performed = planned.entries[entry].sets.first(where: \.isWorking)?.weightKg
            planned.entries[entry].sets = prescription(target).map {
                WorkoutSet(weightKg: $0.weightKg ?? performed, reps: $0.reps, rpe: $0.targetRPE)
            }
        }
        return ConcurrentFatigue.legDemand(of: planned, lowerBody: lowerBody)
    }
}
