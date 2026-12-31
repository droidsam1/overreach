import Domain
import Foundation

/// Local, descriptive comparison of the second session of a run and lift pairing with matched sessions done alone
/// (`personal-comparable-observations`, heuristic). It sets no wait time and changes no schedule or advice.
public enum RunLiftPairingComparison {
    public static let evidence = EvidenceReference(key: "personal-comparable-observations", level: .heuristic)

    public enum Order: String, Hashable, Sendable { case runThenLift, liftThenRun }

    /// Hours from the end of the first session to the start of the second.
    public enum Interval: Hashable, Sendable { case underThreeHours, threeToTwentyFourHours, oneToTwoDays }

    public enum RunType: Hashable, Sendable { case easy, hard, unknown }

    /// What is measured on the second session. Different exercises and run protocols are never pooled.
    public enum Outcome: Hashable, Sendable {
        case lift(exercise: UUID)
        /// Nil when the athlete has not named the protocol.
        case run(protocolName: String?)
    }

    public struct Kind: Hashable, Sendable {
        public let order: Order
        /// Leg demand of the lift in the pairing.
        public let legDemand: ConcurrentFatigue.LegDemand
        public let runType: RunType
        public let outcome: Outcome
    }

    public struct Group: Hashable, Sendable {
        public let kind: Kind
        public let interval: Interval
        /// Both sessions started on one local day.
        public let sameDay: Bool
    }

    /// Reported by the athlete. No report is not proof of no symptoms.
    public enum Symptom: Hashable, Sendable {
        case pain, soreness, heavyOrLimitedLegs, fatigue, illness, warningSigns
    }

    /// One exercise of a completed lift, with the context the athlete confirmed.
    public struct Lift: Sendable {
        public let session: StrengthSession
        public let entryID: UUID
        /// The confirmed training goal. Unknown goals match nothing.
        public let goal: String?
        public let context: LiftingReadinessComparison.Context?
        /// False for travel, unusual stress, other sessions or cycle context that prevent a match.
        public let contextEligible: Bool

        public init(
            session: StrengthSession, entryID: UUID, goal: String?,
            context: LiftingReadinessComparison.Context?, contextEligible: Bool
        ) {
            self.session = session
            self.entryID = entryID
            self.goal = goal
            self.context = context
            self.contextEligible = contextEligible
        }
    }

    /// One run whose speed at comparable reported effort can be matched.
    public struct Run: Sendable {
        public let goal: String?
        public let observation: RunningRecoveryComparison.Observation

        /// The observation's recovery readings and heart rate segment are not used.
        public init(goal: String?, observation: RunningRecoveryComparison.Observation) {
            self.goal = goal
            self.observation = observation
        }
    }

    /// Everything recorded, used to find the first session of each pairing.
    public struct History: Sendable {
        public let runs: [RunActivity]
        public let strength: [StrengthSession]
        public let lowerBody: Set<UUID>
        /// Confirmed planned purpose by `RunActivity.id`.
        public let purposes: [String: PlannedRun.Purpose]
        public let checkIns: [CheckIn]
        public let painReports: [RunPainReport]
        /// Runs and lifts are complete from this date. Without it no session is placed.
        public let coveredSince: Date?

        public init(
            runs: [RunActivity], strength: [StrengthSession], lowerBody: Set<UUID>,
            purposes: [String: PlannedRun.Purpose] = [:], checkIns: [CheckIn] = [],
            painReports: [RunPainReport] = [], coveredSince: Date?
        ) {
            self.runs = runs
            self.strength = strength
            self.lowerBody = lowerBody
            self.purposes = purposes
            self.checkIns = checkIns
            self.painReports = painReports
            self.coveredSince = coveredSince
        }
    }

    public enum Exclusion: Hashable, Sendable {
        case lift(LiftingReadinessComparison.Exclusion)
        case run(RunningRecoveryComparison.Exclusion)
        /// Unknown training goal.
        case goal
        /// History does not reach far enough back to know what came before.
        case coverage
        /// More than one session of the other discipline came before, so the pairing is ambiguous.
        case competing
        case unmatched
    }

    /// A measured session on which the athlete reported symptoms.
    public struct SymptomReport: Hashable, Sendable {
        public let sessionID: String
        public let outcome: Outcome
        public let symptoms: Set<Symptom>
    }

    /// A pairing whose timestamps cannot place it in an hour interval.
    public struct MissingInterval: Hashable, Sendable {
        public let sessionID: String
        public let kind: Kind
        public let symptoms: Set<Symptom>
    }

    public enum Pattern: Hashable, Sendable { case insufficient, similarOutput, lowerOutput }

    public struct GroupResult: Sendable {
        public let group: Group
        public let pairs: Int
        /// Eligible second sessions without a matched session done alone.
        public let unmatched: Int
        /// Paired minus alone: completed reps for a lift, percent of speed for a run.
        public let differences: LiftingReadinessComparison.Spread
        /// Paired minus alone reported RPE of the first working set. Empty for runs, which match on effort.
        public let effortDifferences: LiftingReadinessComparison.Spread
        /// Kept out of the differences above.
        public let symptomatic: [SymptomReport]
        /// Paired sessions that could not be measured.
        public let excluded: [Exclusion: Int]
        /// Compared lifts in which a later set was skipped, lighter or shorter than prescribed.
        public let shortOfPrescription: Int
        /// A session of this pairing had symptoms, fell short or could not be compared.
        public let isContradicted: Bool
        public let pattern: Pattern

        /// Repeated pairings with similar output and nothing recorded against them. A lift also needs as many
        /// pairs with recorded effort, which did not rise.
        public var isRepeatedlyTolerated: Bool {
            guard pattern == .similarOutput, !isContradicted else { return false }
            guard case .lift = group.kind.outcome else { return true }
            guard effortDifferences.count >= RunLiftPairingComparison.minimumPairs,
                  let effort = effortDifferences.median else { return false }
            return effort < RunLiftPairingComparison.higherEffort
        }
    }

    public struct Result: Sendable {
        public let groups: [GroupResult]
        public let missingIntervals: [MissingInterval]
        /// Sessions with symptoms outside a group: done alone, or excluded before they could be placed.
        public let otherSymptomatic: [SymptomReport]
        public let exclusions: [Exclusion: Int]
    }

    /// Product heuristics without validated thresholds. They are below the floors any display would need.
    public static let minimumPairs = 3
    public static let lowerReps = 1.0
    public static let lowerSpeedPercent = 2.0
    public static let higherEffort = 1.0

    /// Looks back 90 local days. Each session done alone is matched at most once per exercise or protocol,
    /// to the nearest date within 14 days, without looking at outcomes.
    public static func evaluate(
        lifts: [Lift], runs: [Run], history: History, through cutoff: Date, calendar: Calendar
    ) -> Result {
        var screening = Screening(history: history, cutoff: cutoff, calendar: calendar)
        screening.screen(lifts)
        screening.screen(runs)
        return screening.result()
    }
}
