import Domain
import Foundation

/// When to seek care, or what is worth discussing with a doctor (`docs/design/cycle-implementation.md` S8). No
/// result names a condition. The windows are heuristic. Pure function.
public enum CycleReferral {
    public static let evidence = EvidenceReference(key: "cycle-regularity", level: .heuristic)
    /// Heuristic: "recent" is today and this many days before.
    public static let recentDays = 1
    /// Heuristic: days looked back for what is worth discussing.
    public static let discussionDays = 90
    /// Bleeding over this many consecutive days is long.
    public static let maximumBleedingDays = 8
    /// Heuristic: spotting more than this many days after a start is between periods.
    public static let spottingAfterStartDays = 8
    /// Heuristic: spotting this close before the next start is not between periods.
    public static let spottingBeforeStartDays = 3
    /// Heuristic: the three blocks of spotting on hormonal contraception.
    public static let hormonalBlockDays = 30
    /// Heuristic: spotting-free days before new spotting on hormonal contraception.
    public static let hormonalQuietDays = 180
    public static let yearWithoutBleedingDays = 365
    /// Heuristic: different heavy-bleeding signs needed.
    public static let heavySignsNeeded = 2
    public static let heavySigns: Set<BleedingSign> = [.largeClots, .doubleProtection, .changingEvery2h, .flooding]
    /// Usable lengths under this many days are short.
    public static let shortCycleDays = 24
    public static let minimumShortCycleAge = 18

    /// While one of these is true, Today shows no training suggestion.
    public enum Urgent: Hashable, Sendable {
        case soakingHourly
        case faintWithHeavyBleeding
        /// `fromToggle`: it comes from the pregnancy-or-breastfeeding toggle, which cannot tell the two apart.
        case bleedingInPregnancy(fromToggle: Bool)
    }

    /// Worth discussing with a doctor; hides nothing.
    public enum Discussion: Hashable, Sendable {
        case longBleeding
        case bleedingBetweenPeriods
        case bleedingBetweenPeriodsOnContraception
        case bleedingAfterAYear
        case heavyBleedingSigns
        case painStopsActivities
        case shortCycles
        case redFlag(MenstrualRedFlags.Reason)

        public var evidence: EvidenceReference {
            if case .redFlag(let reason) = self { return reason.evidence }
            return CycleReferral.evidence
        }
    }

    public struct Input: Sendable {
        public var today: CalendarDay
        public var mode: CycleTrackingMode
        /// Merged bleeding days (`CycleLogMerge`).
        public var events: [MenstrualEvent]
        public var logs: [CycleDayLog]
        /// `false` after a failed read: nothing is concluded from missing bleeding (`CycleReading`).
        public var isComplete: Bool
        public var birthYear: Int?
        public var pregnancyOrBreastfeeding: Bool
        public var noPeriodForAYear: Bool?
        public var cycleRecordsCompleteFrom: CalendarDay?
        public var previouslyIrregular: Bool
        public var pausedUntil: CalendarDay?

        public init(
            today: CalendarDay, mode: CycleTrackingMode, events: [MenstrualEvent] = [], logs: [CycleDayLog] = [],
            isComplete: Bool = true, birthYear: Int? = nil, pregnancyOrBreastfeeding: Bool = false,
            noPeriodForAYear: Bool? = nil, cycleRecordsCompleteFrom: CalendarDay? = nil,
            previouslyIrregular: Bool = false, pausedUntil: CalendarDay? = nil
        ) {
            self.today = today
            self.mode = mode
            self.events = events
            self.logs = logs
            self.isComplete = isComplete
            self.birthYear = birthYear
            self.pregnancyOrBreastfeeding = pregnancyOrBreastfeeding
            self.noPeriodForAYear = noPeriodForAYear
            self.cycleRecordsCompleteFrom = cycleRecordsCompleteFrom
            self.previouslyIrregular = previouslyIrregular
            self.pausedUntil = pausedUntil
        }
    }

    public struct Result: Hashable, Sendable {
        public var urgent: [Urgent] = []
        public var discussion: [Discussion] = []
    }

    public static func evaluate(_ input: Input, calendar: Calendar = .current) -> Result {
        // With tracking off the app reads no cycle data.
        guard input.mode != .off else { return Result() }
        return Result(
            urgent: urgent(input, calendar: calendar), discussion: discussion(input, calendar: calendar)
        )
    }

    /// A pause never hides something that needs care now, so today's and yesterday's entries are all read.
    private static func urgent(_ input: Input, calendar: Calendar) -> [Urgent] {
        let recent = input.today.adding(days: -recentDays, calendar: calendar)...input.today
        let logs = input.logs.filter { recent.contains($0.day) }
        var result: [Urgent] = []
        if logs.contains(where: { $0.bleedingSigns?.contains(.soakingHourly) == true }) {
            result.append(.soakingHourly)
        }
        if logs.contains(where: { log in
            let signs = log.bleedingSigns ?? []
            return signs.contains(.faintOrDizzy) && (log.flow == .heavy || signs.contains(.soakingHourly))
        }) {
            result.append(.faintWithHeavyBleeding)
        }
        let bleeding = input.events.contains { recent.contains($0.day) } || logs.contains { $0.flow == .spotting }
        let pregnant = input.mode == .pregnancy
        if bleeding, pregnant || (input.pregnancyOrBreastfeeding && input.mode != .postpartum) {
            result.append(.bleedingInPregnancy(fromToggle: !pregnant))
        }
        return result
    }

    private static func discussion(_ input: Input, calendar: Calendar) -> [Discussion] {
        let history = CycleHistory(
            events: input.events, logs: input.logs, pausedUntil: input.pausedUntil, isComplete: input.isComplete,
            on: input.today, calendar: calendar
        )
        let window = input.today.adding(days: 1 - discussionDays, calendar: calendar)...input.today
        let natural = input.mode == .naturalCycle && !input.pregnancyOrBreastfeeding
        let spotting = history.logs.filter { $0.flow == .spotting }.map(\.day)
        let logs = history.logs.filter { window.contains($0.day) }
        var result: [Discussion] = []
        if natural, history.bleedingRuns(calendar: calendar).contains(where: { run in
            window.contains(run.upperBound)
                && CyclePhaseEstimator.days(from: run.lowerBound, to: run.upperBound, calendar: calendar)
                    >= maximumBleedingDays
        }) {
            result.append(.longBleeding)
        }
        if natural, spotting.contains(where: { window.contains($0) && isBetweenPeriods($0, history, calendar) }) {
            result.append(.bleedingBetweenPeriods)
        }
        if input.mode == .hormonalContraception, !input.pregnancyOrBreastfeeding,
           isHormonalSpotting(spotting, history, calendar) {
            result.append(.bleedingBetweenPeriodsOnContraception)
        }
        if isBleedingAfterAYear(input, history, window: window, calendar: calendar) {
            result.append(.bleedingAfterAYear)
        }
        let signs = logs.reduce(into: Set<BleedingSign>()) { $0.formUnion($1.bleedingSigns ?? []) }
        if signs.intersection(heavySigns).count >= heavySignsNeeded { result.append(.heavyBleedingSigns) }
        if signs.contains(.stopsActivities) { result.append(.painStopsActivities) }
        if natural, hasShortCycles(history, birthYear: input.birthYear) { result.append(.shortCycles) }
        if natural { result += redFlags(input, history, calendar: calendar).map(Discussion.redFlag) }
        return result
    }

    private static func isBetweenPeriods(_ day: CalendarDay, _ history: CycleHistory, _ calendar: Calendar) -> Bool {
        guard let start = history.starts.last(where: { $0 <= day }),
              CyclePhaseEstimator.days(from: start, to: day, calendar: calendar) > spottingAfterStartDays
        else { return false }
        guard let next = history.starts.first(where: { $0 > day }) else { return true }
        return CyclePhaseEstimator.days(from: day, to: next, calendar: calendar) > spottingBeforeStartDays
    }

    private static func isHormonalSpotting(
        _ spotting: [CalendarDay], _ history: CycleHistory, _ calendar: Calendar
    ) -> Bool {
        let ages = spotting.map { CyclePhaseEstimator.days(from: $0, to: history.today, calendar: calendar) }
        let everyBlock = (0..<3).allSatisfy { block in
            ages.contains { $0 / hormonalBlockDays == block }
        }
        let quietEnd = hormonalBlockDays + hormonalQuietDays
        let isNew = ages.contains { $0 < hormonalBlockDays }
            && !ages.contains { (hormonalBlockDays..<quietEnd).contains($0) }
        let loggedLongEnough = history.logs.first.map {
            CyclePhaseEstimator.days(from: $0.day, to: history.today, calendar: calendar) > quietEnd
        } ?? false
        return everyBlock || (isNew && loggedLongEnough)
    }

    private static func isBleedingAfterAYear(
        _ input: Input, _ history: CycleHistory, window: ClosedRange<CalendarDay>, calendar: Calendar
    ) -> Bool {
        guard input.mode == .menopause || (input.mode == .naturalCycle && !input.pregnancyOrBreastfeeding) else {
            return false
        }
        let days = Set(history.events.map(\.day) + history.logs.filter { $0.flow == .spotting }.map(\.day)).sorted()
        if input.mode == .menopause, input.noPeriodForAYear == true, days.contains(where: window.contains) {
            return true
        }
        guard history.isComplete else { return false }
        return zip(days, days.dropFirst()).contains { previous, day in
            window.contains(day)
                && CyclePhaseEstimator.days(from: previous, to: day, calendar: calendar) >= yearWithoutBleedingDays
        }
    }

    private static func hasShortCycles(_ history: CycleHistory, birthYear: Int?) -> Bool {
        guard let age = CycleAge(birthYear: birthYear, year: history.today.year),
              age.years >= minimumShortCycleAge else { return false }
        let latest = history.usableRecentDays.suffix(2)
        return latest.count == 2 && latest.allSatisfy { $0 < shortCycleDays }
    }

    private static func redFlags(
        _ input: Input, _ history: CycleHistory, calendar: Calendar
    ) -> [MenstrualRedFlags.Reason] {
        guard history.isComplete, let first = input.cycleRecordsCompleteFrom else { return [] }
        return MenstrualRedFlags.evaluate(
            .init(
                mode: input.mode, events: history.events, coveredFrom: max(first, input.pausedUntil ?? first),
                previouslyIrregular: input.previouslyIrregular
            ),
            on: input.today, calendar: calendar
        )
    }
}
