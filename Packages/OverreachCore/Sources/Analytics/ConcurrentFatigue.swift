import Domain
import Foundation

/// One model of how strength and running sessions affect each other (`concurrent-residual-fatigue`, ADR-0058).
///
/// The evidence supports rule-based windows by system, not numeric per-muscle recovery curves: recovery after heavy
/// lower-body work varies with volume, proximity to failure, exercise and the person, and the repeated-bout effect
/// shortens it. So the model answers one question with reasons: *how compatible is this session on this day, given
/// the recorded and planned sessions around it?* Pure; every threshold is a labelled heuristic in `Settings`.
///
/// Systems: the legs (neuromuscular, from lower-body strength and hard runs) and the aerobic system (runs). Upper-body
/// strength leaves running untouched and is always compatible with a run.
public enum ConcurrentFatigue {
    public static let evidence = EvidenceReference(key: "concurrent-residual-fatigue", level: .limited)

    /// How hard a strength session works the legs.
    public enum LegDemand: Int, Hashable, Sendable, Comparable {
        case none, moderate, heavy

        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public struct Settings: Sendable {
        /// Lower-body working sets from which a session is heavy for the legs.
        public var heavyLegSets = 8
        /// A lower-body working set at this RPE or higher makes the session heavy.
        public var heavyRPE = 9.0
        /// A loaded lower-body working set of this many reps or fewer is a heavy, low-rep set.
        public var lowRepMaximum = 5
        /// Low-rep lower-body working sets from which a session is heavy.
        public var lowRepSets = 3
        /// Whole days that must separate two heavy-leg sessions (48 h).
        public var minimumHeavyLegGapDays = 2
        /// Fewer hours than this between two sessions on one day is a short gap.
        public var sameDayGapHours = 3.0

        public init() {}
    }

    public enum SessionKind: Hashable, Sendable {
        /// Upper-body-only strength is `.strength(legs: .none)`.
        case strength(legs: LegDemand)
        /// `hard`: quality, long or race, or a recorded run with a notable carry-over (`RunCarryover`).
        case run(hard: Bool)
    }

    /// A recorded or planned session, as the model sees it.
    public struct Session: Hashable, Sendable {
        public let day: CalendarDay
        public let kind: SessionKind
        /// Start and end when known, for sessions on the same day.
        public let start: Date?
        public let end: Date?

        public init(day: CalendarDay, kind: SessionKind, start: Date? = nil, end: Date? = nil) {
            self.day = day
            self.kind = kind
            self.start = start
            self.end = end
        }
    }

    public enum Verdict: Int, Hashable, Sendable, Comparable {
        case compatible, caution, conflict

        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public enum Reason: Hashable, Sendable {
        /// A hard run the day after a heavy leg session.
        case hardRunAfterHeavyLegs(CalendarDay)
        /// An easy run the day after a heavy leg session.
        case easyRunAfterHeavyLegs(CalendarDay)
        /// A hard run the day after a moderate leg session.
        case hardRunAfterLegs(CalendarDay)
        /// A heavy leg session closer than `minimumHeavyLegGapDays` to another one.
        case heavyLegsTooClose(CalendarDay)
        /// A heavy leg session the day after a hard run.
        case heavyLegsAfterHardRun(CalendarDay)
        /// A run and leg work on the same day. `runFirst` is nil when the order is unknown; `gapHours` is the time
        /// between the end of the first and the start of the second when both are known.
        case sameDay(runFirst: Bool?, gapHours: Double?)
        /// Same day, with fewer than `sameDayGapHours` between the two.
        case shortGap(hours: Double)
    }

    public struct Answer: Hashable, Sendable {
        public let verdict: Verdict
        public let reasons: [Reason]
        public let evidence: EvidenceReference

        public static let compatible = Answer(verdict: .compatible, reasons: [], evidence: ConcurrentFatigue.evidence)
    }

    // MARK: - Leg demand

    /// Exercises whose primary muscles include a lower-body muscle.
    public static func lowerBodyExercises(_ exercises: [Exercise]) -> Set<UUID> {
        Set(exercises.lazy.filter { $0.primaryMuscles.contains { $0.region == .lower } }.map(\.id))
    }

    /// Heavy with `heavyLegSets` or more lower-body working sets, a lower-body working set at `heavyRPE` or higher,
    /// or `lowRepSets` or more loaded lower-body working sets of `lowRepMaximum` reps or fewer (heavy relative loads on
    /// multi-joint leg work recover more slowly); moderate with any other lower-body working set.
    public static func legDemand(
        of session: StrengthSession, lowerBody: Set<UUID>, settings: Settings = .init()
    ) -> LegDemand {
        let sets = session.entries.filter { lower in lowerBody.contains(lower.exerciseID) }.flatMap(\.sets)
            .filter(\.isWorking)
        guard !sets.isEmpty else { return .none }
        let lowRep = sets.filter { set in
            set.reps.map { (1...settings.lowRepMaximum).contains($0) } == true && (set.weightKg ?? 0) > 0
        }
        let heavy = sets.count >= settings.heavyLegSets
            || sets.contains { ($0.rpe ?? 0) >= settings.heavyRPE }
            || lowRep.count >= settings.lowRepSets
        return heavy ? .heavy : .moderate
    }

    /// A recorded strength session as the model sees it.
    public static func session(
        _ strength: StrengthSession, lowerBody: Set<UUID>, calendar: Calendar, settings: Settings = .init()
    ) -> Session {
        Session(day: CalendarDay(strength.startedAt, calendar: calendar),
                kind: .strength(legs: legDemand(of: strength, lowerBody: lowerBody, settings: settings)),
                start: strength.startedAt, end: strength.endedAt)
    }

    /// A recorded run: hard when its carry-over is notable, so unaccustomed, long or hilly runs count as hard for a
    /// novice and the repeated-bout effect keeps the same run easy for a habituated runner.
    public static func session(_ run: RunActivity, carryover: RunCarryover.Assessment, calendar: Calendar) -> Session {
        Session(day: CalendarDay(run.startedAt, calendar: calendar), kind: .run(hard: carryover.level == .notable),
                start: run.startedAt, end: run.startedAt.addingTimeInterval(run.durationSeconds))
    }

    /// Planned purposes that make a run hard for the legs. Rest is not a run.
    public static func isHard(_ purpose: PlannedRun.Purpose) -> Bool {
        [.intervals, .tempo, .threshold, .long, .race].contains(purpose)
    }

    // MARK: - Compatibility

    /// How compatible `candidate` is with the sessions around it. Sessions more than one day away do not matter,
    /// except heavy leg sessions within `minimumHeavyLegGapDays` of a heavy candidate.
    public static func compatibility(
        of candidate: Session, with others: [Session], calendar: Calendar = .current, settings: Settings = .init()
    ) -> Answer {
        var findings: [(Verdict, Reason)] = []
        for other in others where other != candidate {
            let offset = days(from: other.day, to: candidate.day, calendar: calendar)
            if let finding = rule(candidate: candidate, other: other, offset: offset, settings: settings) {
                findings.append(finding)
            }
            if offset == 0, let gap = shortGap(candidate, other, settings: settings) {
                findings.append((.caution, gap))
            }
        }
        guard let worst = findings.map(\.0).max() else { return .compatible }
        return Answer(verdict: worst, reasons: findings.map(\.1), evidence: evidence)
    }

    /// `offset` is whole days from `other` to `candidate`: 1 means `other` was the day before.
    private static func rule(
        candidate: Session, other: Session, offset: Int, settings: Settings
    ) -> (Verdict, Reason)? {
        guard offset != 0 else {
            // A run and any leg work on one day.
            switch (candidate.kind, other.kind) {
            case let (.run, .strength(legs)) where legs != .none, let (.strength(legs), .run) where legs != .none:
                return (.caution, sameDay(candidate, other))
            default:
                return nil
            }
        }
        return adjacentRule(candidate: candidate, other: other, offset: offset, settings: settings)
    }

    private static func adjacentRule(
        candidate: Session, other: Session, offset: Int, settings: Settings
    ) -> (Verdict, Reason)? {
        switch (candidate.kind, other.kind) {
        case let (.run(hard), .strength(legs)) where offset == 1 && legs == .heavy:
            hard ? (.conflict, .hardRunAfterHeavyLegs(other.day)) : (.caution, .easyRunAfterHeavyLegs(other.day))
        case (.run(true), .strength(.moderate)) where offset == 1:
            (.caution, .hardRunAfterLegs(other.day))
        case (.strength(.heavy), .run(true)) where offset == 1:
            (.caution, .heavyLegsAfterHardRun(other.day))
        // The other side of the same pairs: a later session the candidate would compromise.
        case (.strength(.heavy), .run(true)) where offset == -1:
            (.conflict, .hardRunAfterHeavyLegs(candidate.day))
        case (.strength(.heavy), .run(false)) where offset == -1:
            (.caution, .easyRunAfterHeavyLegs(candidate.day))
        case (.strength(.moderate), .run(true)) where offset == -1:
            (.caution, .hardRunAfterLegs(candidate.day))
        case (.run(true), .strength(.heavy)) where offset == -1:
            (.caution, .heavyLegsAfterHardRun(candidate.day))
        case (.strength(.heavy), .strength(.heavy)) where abs(offset) < settings.minimumHeavyLegGapDays:
            (.conflict, .heavyLegsTooClose(other.day))
        default:
            nil
        }
    }

    private static func sameDay(_ lhs: Session, _ rhs: Session) -> Reason {
        let run = if case .run = lhs.kind { lhs } else { rhs }
        let lift = run == lhs ? rhs : lhs
        guard let runStart = run.start, let liftStart = lift.start else {
            return .sameDay(runFirst: nil, gapHours: nil)
        }
        let runFirst = runStart < liftStart
        let (first, second) = runFirst ? (run, lift) : (lift, run)
        let gap = (first.end ?? first.start).flatMap { end in second.start.map { $0.timeIntervalSince(end) / 3_600 } }
        return .sameDay(runFirst: runFirst, gapHours: gap.map { max(0, $0) })
    }

    private static func shortGap(_ lhs: Session, _ rhs: Session, settings: Settings) -> Reason? {
        guard case let .sameDay(_, gap?) = sameDay(lhs, rhs), gap < settings.sameDayGapHours,
              lhs.isLegOrRun && rhs.isLegOrRun, lhs.isRun != rhs.isRun else { return nil }
        return .shortGap(hours: gap)
    }

    static func days(from start: CalendarDay, to end: CalendarDay, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: start.startDate(in: calendar), to: end.startDate(in: calendar)).day ?? 0
    }
}

extension ConcurrentFatigue.Session {
    fileprivate var isRun: Bool { if case .run = kind { true } else { false } }
    fileprivate var isLegOrRun: Bool {
        switch kind {
        case .run: true
        case let .strength(legs): legs != .none
        }
    }
}
