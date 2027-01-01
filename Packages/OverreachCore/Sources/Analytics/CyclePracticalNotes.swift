import Domain
import Foundation

/// When each practical note of the cycle screen applies (`cycle-practical-notes`,
/// `docs/design/cycle-implementation.md` S12). No load change, supplement or dose. Pure functions.
public enum CyclePracticalNotes {
    public static let evidence = EvidenceReference(key: "cycle-practical-notes", level: .limited)
    /// A race checklist is coaching practice.
    public static let raceEvidence = EvidenceReference(key: "cycle-practical-notes", level: .heuristic)
    public static let fuellingEvidence = EvidenceReference(key: "cycle-luteal-nutrition", level: .limited)
    /// Heuristic: days of heavy flow in the latest period before suggesting a ferritin check.
    public static let heavyFlowDays = 2
    /// Heuristic: how far back a heavy-bleeding sign counts.
    public static let heavySignDays = 90
    /// Heuristic: period length assumed while none has been observed to its end.
    public static let unknownBleedingDays = 5

    /// A hot day in the likely luteal window.
    public static func runsWarmer(heat: RunHeatContext.Tier?, phase: CyclePhase?) -> Bool {
        heat != nil && (phase == .luteal || phase == .lateLuteal)
    }

    /// The first goal target date or planned race, from today on, that falls from the first predicted start day to
    /// the last one plus the median bleeding length − 1.
    public static func raceDay(
        goal: TrainingGoal?, predicted: ClosedRange<CalendarDay>?, history: CycleHistory,
        calendar: Calendar = .current
    ) -> CalendarDay? {
        guard let goal, let predicted else { return nil }
        let last = predicted.upperBound.adding(days: bleedingDays(history, calendar: calendar) - 1, calendar: calendar)
        let races = goal.scheduledRuns
            .filter { $0.purpose == .race && !$0.isPostponed && $0.completion == nil }
            .map(\.day)
        return (races + [goal.targetDate].compactMap { $0 })
            .filter { $0 >= history.today && (predicted.lowerBound...last).contains($0) }
            .min()
    }

    /// Heavy flow on `heavyFlowDays` of the latest period (natural cycle), or a heavy sign in the last
    /// `heavySignDays`.
    public static func asksFerritinCheck(
        history: CycleHistory, isNaturalCycle: Bool, calendar: Calendar = .current
    ) -> Bool {
        let since = history.today.adding(days: 1 - heavySignDays, calendar: calendar)
        // The urgent sign is not among the referral's counted ones, but it is heavy bleeding too.
        let signs = CycleReferral.heavySigns.union([.soakingHourly])
        let hasSign = history.logs.contains { log in
            log.day >= since && !(log.bleedingSigns ?? []).isDisjoint(with: signs)
        }
        if hasSign { return true }
        guard isNaturalCycle, let start = history.lastStart,
              let period = history.bleedingRuns(calendar: calendar).last(where: { $0.contains(start) })
        else { return false }
        return history.events.filter { period.contains($0.day) && $0.flow == .heavy }.count >= heavyFlowDays
    }

    /// Median length of the latest periods that have ended, rounded up.
    static func bleedingDays(_ history: CycleHistory, calendar: Calendar) -> Int {
        let yesterday = history.today.adding(days: -1, calendar: calendar)
        let starts = Set(history.starts)
        let lengths = history.bleedingRuns(calendar: calendar)
            .filter { $0.upperBound < yesterday && starts.contains($0.lowerBound) }
            .suffix(CycleHistory.recentCycles)
            .map { CyclePhaseEstimator.days(from: $0.lowerBound, to: $0.upperBound, calendar: calendar) + 1 }
        return lengths.isEmpty ? unknownBleedingDays : Int(CycleHistory.median(lengths).rounded(.up))
    }
}
