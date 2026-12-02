import Domain
import Foundation

/// Evidence behind the localized pain guidance. Key matches `docs/evidence.md` (ADR-0012, ADR-0051).
public enum LocalizedPainEvidence {
    /// Pain monitoring, red flags and bone stress pain: limited (ADR-0051).
    public static let guidance = EvidenceReference(key: "localized-pain-guidance", level: .limited)
    /// The 3-day episode gap, the 7 days and the 3 reports in 30 days are product heuristics.
    public static let heuristic = EvidenceReference(key: "localized-pain-guidance", level: .heuristic)
}

/// Conservative guidance for one localized pain or soreness area reported in the check-in (ADR-0051). It never
/// diagnoses and carries no weight in the readiness light: it changes which exercise to do, not whether to train.
public enum LocalizedPainGuidance {
    public struct Settings: Hashable, Sendable {
        /// Severity during activity above this (0-10) is not tolerated. Silbernagel 2007 tolerates up to 5; 3 is the
        /// more cautious product default shared with run pain.
        public var toleratedSeverity: Int
        /// Reports of the same zone at most this many days apart belong to one episode.
        public var episodeGapDays: Int
        /// An episode this long (today is day 1) needs a clinician; soreness from hard work resolves in 5-7 days.
        public var longEpisodeDays: Int
        /// This many reports of the zone in the window, over more than one episode, count as recurrence.
        public var recurrenceReports: Int
        /// Days looked back for reports, today included.
        public var windowDays: Int

        public init(
            toleratedSeverity: Int = RunPainReport.defaultToleratedSeverity, episodeGapDays: Int = 3,
            longEpisodeDays: Int = 7, recurrenceReports: Int = 3, windowDays: Int = 30
        ) {
            self.toleratedSeverity = toleratedSeverity
            self.episodeGapDays = episodeGapDays
            self.longEpisodeDays = longEpisodeDays
            self.recurrenceReports = recurrenceReports
            self.windowDays = windowDays
        }
    }

    public enum Level: String, Hashable, Sendable {
        case seeClinicianNow, modifyAndSeeClinician, modifyLoad, expectedSoreness
    }

    public enum Reason: Hashable, Sendable {
        case redFlag(LocalizedPain.RedFlag)
        case suddenOnsetLimitsMovement
        case tinglingInLowerBack
        case worseThanYesterday
        case limitsMovement
        case severityAboveTolerance(Int)
        case notSettledOvernight
        case longEpisode(days: Int)
        case recurrence(reports: Int)
        case diffuseDullSoreness

        public var evidence: EvidenceReference {
            switch self {
            case .redFlag, .suddenOnsetLimitsMovement, .tinglingInLowerBack, .severityAboveTolerance,
                 .notSettledOvernight, .diffuseDullSoreness:
                LocalizedPainEvidence.guidance
            case .worseThanYesterday, .limitsMovement, .longEpisode, .recurrence:
                LocalizedPainEvidence.heuristic
            }
        }
    }

    public struct Result: Hashable, Sendable {
        public let level: Level
        public let zone: LocalizedPain.Zone
        /// Days since the first report of this zone in the current episode; today is day 1.
        public let episodeDays: Int
        /// Days with this zone reported in the window, today included.
        public let recentReports: Int
        /// Running waits; low-impact cardio is the alternative while pain-free.
        public let pausesRunning: Bool
        /// A red flag that needs medical care today, not only before the next session (IFOMPT 2020, ADR-0051).
        public let needsCareToday: Bool
        public let reasons: [Reason]
        public let evidence: EvidenceReference
    }

    /// The guidance for today's pain report; `nil` when today has none (or no zone). `history` may include today.
    public static func evaluate(
        today: CheckIn?, history: [CheckIn], settings: Settings = .init(), calendar: Calendar = .current
    ) -> Result? {
        guard let today, let pain = today.localizedPain, let zone = pain.zone else { return nil }
        let window = today.day.adding(days: 1 - settings.windowDays, calendar: calendar)...today.day
        let reported = history.filter {
            $0.day != today.day && window.contains($0.day) && $0.localizedPain?.zone == zone
        }
        let days = Set(reported.map(\.day)).union([today.day]).sorted(by: >)
        let starts = episodeStarts(days, settings: settings, calendar: calendar)
        let episodeDays = (starts.first.map { Self.days(from: $0, to: today.day, calendar: calendar) } ?? 0) + 1

        var reasons = urgent(pain, zone: zone)
        var level = Level.seeClinicianNow
        if reasons.isEmpty {
            let long = episodeDays >= settings.longEpisodeDays
            if pain.needsFollowUp {
                reasons = escalators(pain, settings: settings)
                if long { reasons.append(.longEpisode(days: episodeDays)) }
                if days.count >= settings.recurrenceReports, starts.count > 1 {
                    reasons.append(.recurrence(reports: days.count))
                }
                level = reasons.isEmpty ? .modifyLoad : .modifyAndSeeClinician
            } else if long {
                // Diffuse soreness from hard work resolves within 5-7 days.
                reasons = [.longEpisode(days: episodeDays)]
                level = .modifyAndSeeClinician
            } else {
                reasons = [.diffuseDullSoreness]
                level = .expectedSoreness
            }
        }
        // Running continues while pain stays tolerated (Silbernagel 2007); a long episode or recurrence alone
        // does not stop it.
        let stopsRunning = reasons.contains {
            switch $0 {
            case .worseThanYesterday, .limitsMovement, .severityAboveTolerance, .notSettledOvernight: true
            default: false
            }
        }
        let pauses = zone.isLowerLimb && (level == .seeClinicianNow || stopsRunning)
        let urgent: Set<LocalizedPain.RedFlag> = [
            .saddleNumbnessOrBladderChange, .darkUrineAfterSevereSoreness, .cannotBearWeight, .feverWithJointPain,
        ]
        let needsCare = !pain.redFlagSet.isDisjoint(with: urgent)
        return Result(
            level: level, zone: zone, episodeDays: episodeDays, recentReports: days.count, pausesRunning: pauses,
            needsCareToday: needsCare, reasons: reasons, evidence: LocalizedPainEvidence.guidance
        )
    }

    private static func urgent(_ pain: LocalizedPain, zone: LocalizedPain.Zone) -> [Reason] {
        var reasons = pain.redFlagSet.sorted().map(Reason.redFlag)
        if pain.onset == .suddenDuringSession, pain.limitsMovement == true {
            reasons.append(.suddenOnsetLimitsMovement)
        }
        if pain.quality == .tinglingOrNumb, zone == .lowerBack { reasons.append(.tinglingInLowerBack) }
        return reasons
    }

    private static func escalators(_ pain: LocalizedPain, settings: Settings) -> [Reason] {
        var reasons: [Reason] = []
        if pain.worseThanYesterday == true { reasons.append(.worseThanYesterday) }
        if pain.limitsMovement == true { reasons.append(.limitsMovement) }
        if let severity = pain.severityDuringActivity, severity > settings.toleratedSeverity {
            reasons.append(.severityAboveTolerance(severity))
        }
        if pain.settledOvernight == false { reasons.append(.notSettledOvernight) }
        return reasons
    }

    /// First day of each episode, newest first. `days` is sorted newest first.
    private static func episodeStarts(_ days: [CalendarDay], settings: Settings, calendar: Calendar) -> [CalendarDay] {
        var starts: [CalendarDay] = []
        var previous: CalendarDay?
        for day in days {
            if let previous, Self.days(from: day, to: previous, calendar: calendar) <= settings.episodeGapDays {
                starts[starts.count - 1] = day
            } else {
                starts.append(day)
            }
            previous = day
        }
        return starts
    }

    private static func days(from start: CalendarDay, to end: CalendarDay, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: start.startDate(in: calendar), to: end.startDate(in: calendar)).day ?? 0
    }
}
