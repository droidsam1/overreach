import Analytics
import Domain
import TrainingServices

extension ContextPack {
    /// Rule identifiers let clients interpret the decision independently of the app's display language.
    public struct Today: Codable, Hashable, Sendable {
        public var readiness: String
        public var reasons: [String]
        public var deload: TodayDeload
        /// Training already done on `period.to`'s day, so a reply does not propose a second session on top of it.
        public var training: TodayTraining?
        /// The app's guidance for today's localized pain report, when there is one (ADR-0051).
        public var painGuidance: PainGuidance?

        public init(
            _ assessment: DailyAssessment, training: DayTraining? = nil,
            painGuidance: LocalizedPainGuidance.Result? = nil
        ) {
            self.training = training.map(TodayTraining.init)
            self.painGuidance = painGuidance.map(PainGuidance.init)
            readiness = assessment.readiness.level.rawValue
            reasons = assessment.readiness.reasons.compactMap(Self.reasonName)
            switch assessment.deload {
            case .inProgress:
                deload = TodayDeload(state: "inProgress")
            case .confirmBreak:
                deload = TodayDeload(state: "confirmBreak")
            case let .proposed(proposal, _, _):
                deload = TodayDeload(state: "proposed", signals: proposal.signals.compactMap(Self.signalName))
            case nil:
                deload = TodayDeload(state: "none")
            }
        }

        // These identifiers are a format contract. Keep the mapping explicit.
        // swiftlint:disable:next cyclomatic_complexity
        private static func reasonName(_ reason: ReadinessReason) -> String? {
            switch reason {
            case .markedSick: "markedSick"
            case .hrvBelowBaseline: "hrvBelowBaseline"
            case .hrvMayReflectCycle: "hrvMayReflectCycle"
            case .restingHeartRateElevated: "restingHeartRateElevated"
            case .phaseBaseline: "phaseBaseline"
            case .possibleLutealShift: "possibleLutealShift"
            case .shortSleep: "shortSleep"
            case .lowEnergy: "lowEnergy"
            case .highSoreness: "highSoreness"
            case .missingData: "missingData"
            default: nil
            }
        }

        /// Reported stress is private check-in context and stays out of what is shared.
        private static func signalName(_ signal: DeloadSignal) -> String? {
            switch signal {
            case .liftsStalled: "liftsStalled"
            case .rpeCreep: "rpeCreep"
            case .performanceDrop: "performanceDrop"
            case .weeksSinceDeload: "weeksSinceDeload"
            case .noDeloadInHistory: "noDeloadInHistory"
            case .weeklyLoadSpike: "weeklyLoadSpike"
            default: recoverySignalName(signal)
            }
        }

        private static func recoverySignalName(_ signal: DeloadSignal) -> String? {
            switch signal {
            case .hrvSuppressed: "hrvTrendBelowBaseline"
            case .restingHeartRateElevated: "restingHeartRateElevated"
            case .shortSleep: "shortSleep"
            case .poorWellbeing: "poorWellbeing"
            default: nil
            }
        }
    }

    /// `level` is `seeClinicianNow`, `modifyAndSeeClinician`, `modifyLoad` or `expectedSoreness`. A rule, not a
    /// diagnosis; the readiness colour does not use it.
    public struct PainGuidance: Codable, Hashable, Sendable {
        public var level: String
        public var zone: String
        public var episodeDays: Int
        public var recentReports: Int
        public var pausesRunning: Bool
        public var needsCareToday: Bool
        public var evidenceKey: String

        init(_ result: LocalizedPainGuidance.Result) {
            level = result.level.rawValue
            zone = result.zone.rawValue
            episodeDays = result.episodeDays
            recentReports = result.recentReports
            pausesRunning = result.pausesRunning
            needsCareToday = result.needsCareToday
            evidenceKey = result.evidence.key
        }
    }

    /// `strength` and `run` say whether one was completed today. `lowerBody` is `none`, `today` or `yesterdayHeavy`.
    public struct TodayTraining: Codable, Hashable, Sendable {
        public var strength: Bool
        public var run: Bool
        public var lowerBody: String
        /// Optional, added after v1 shipped. Whole calendar days since the last heavy lower-body session; 0 is today.
        public var daysSinceHeavyLegs: Int?
        /// Optional, added after v1 shipped. Whole calendar days since the last run; 0 is today.
        public var daysSinceRun: Int?
        /// Optional, added after v1 shipped. Today's check-in soreness, 0 (none) … 3 (very sore).
        public var soreness: Int?

        init(_ training: DayTraining) {
            daysSinceHeavyLegs = training.daysSinceHeavyLegs
            daysSinceRun = training.daysSinceRun
            soreness = training.soreness
            strength = training.hasStrength
            run = training.hasRun
            lowerBody = switch training.lowerBody {
            case .none: "none"
            case .today: "today"
            case .yesterdayHeavy: "yesterdayHeavy"
            }
        }
    }

    public struct TodayDeload: Codable, Hashable, Sendable {
        public var state: String
        public var signals: [String]?
    }
}
