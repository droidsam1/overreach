import Domain
import Foundation

/// Checks planned runs for intensity mix, long-run share, weekly increase and taper (ADR-0061). Findings are
/// suggestions: nothing changes the plan (as ADR-0013).
public enum RunningPlanReview {
    public static let distributionEvidence = EvidenceReference(key: "running-intensity-distribution", level: .heuristic)
    public static let taperEvidence = EvidenceReference(key: "running-race-taper", level: .limited)

    public struct Settings: Sendable {
        public var maximumHardSessions = 2
        /// Threshold up to 10% and intervals up to 8% of weekly distance, about 20% with some margin.
        public var maximumHardShare = 0.25
        /// A long run above 30% of the week, or 1.5 times an average run when that is more (three runs: 50%).
        public var maximumLongShare = 0.3
        public var longRunShareOverAverage = 1.5
        public var maximumLongRunMinutes = 150
        public var maximumWeeklyIncrease = 0.3
        public var minimumTaperReduction = 0.3

        public init() {}
    }

    public enum Finding: Sendable, Equatable {
        case manyHardSessions(week: CalendarDay, count: Int)
        case hardShare(week: CalendarDay, fraction: Double)
        case longRunShare(week: CalendarDay, fraction: Double)
        case longRunLength(week: CalendarDay, minutes: Int)
        case weeklyIncrease(week: CalendarDay, fraction: Double)
        case missingTaper(race: CalendarDay)
        /// Some runs of the week have no duration, so its shares and increase were not checked.
        case missingDurations(week: CalendarDay)

        public var evidence: EvidenceReference {
            if case .missingTaper = self { return RunningPlanReview.taperEvidence }
            return RunningPlanReview.distributionEvidence
        }
    }

    /// Reviews the seven-day weeks starting today. Optional, postponed, completed and rest entries are left out.
    /// `targetDate` stands for the race when the schedule has no primary race. Recorded runs give the days before
    /// today in the taper comparison and, when the read succeeded, the first week's progression baseline.
    public static func findings(
        schedule: [PlannedRun], targetDate: CalendarDay?, today: CalendarDay, calendar: Calendar,
        runs recorded: [RunActivity] = [], historyComplete: Bool = true, settings: Settings = .init()
    ) -> [Finding] {
        let pending = schedule.filter {
            $0.day >= today && $0.purpose != .rest && !$0.isPostponed && !$0.isOptional && $0.completion == nil
        }
        let weeks = Dictionary(grouping: pending) { days(from: today, to: $0.day, calendar: calendar) / 7 }
        var result: [Finding] = []
        var previousMinutes = historyComplete ? baselineMinutes(recorded, today: today, calendar: calendar) : nil
        var previousIndex = -1
        for index in weeks.keys.sorted() {
            let runs = weeks[index, default: []]
            let start = today.adding(days: index * 7, calendar: calendar)
            let hard = runs.filter(isHard)
            if hard.count > settings.maximumHardSessions {
                result.append(.manyHardSessions(week: start, count: hard.count))
            }
            let known = runs.compactMap(\.durationMinutes)
            guard known.count == runs.count, known.reduce(0, +) > 0 else {
                result.append(.missingDurations(week: start))
                previousMinutes = nil
                continue
            }
            let total = known.reduce(0, +)
            let hardShare = Double(hard.reduce(0) { $0 + hardMinutes($1) }) / Double(total)
            // One quality run among very few is not a distribution.
            if runs.count >= 3, hardShare > settings.maximumHardShare {
                result.append(.hardShare(week: start, fraction: hardShare))
            }
            let longest = runs.filter { $0.purpose == .long }.compactMap(\.durationMinutes).max() ?? 0
            let longShare = Double(longest) / Double(total)
            let allowed = max(settings.maximumLongShare, settings.longRunShareOverAverage / Double(runs.count))
            if runs.count >= 3, longShare > allowed {
                result.append(.longRunShare(week: start, fraction: longShare))
            }
            if longest > settings.maximumLongRunMinutes {
                result.append(.longRunLength(week: start, minutes: longest))
            }
            if let previousMinutes, previousIndex == index - 1, !runs.contains(where: { $0.purpose == .race }) {
                let increase = (Double(total) - previousMinutes) / previousMinutes
                if increase > settings.maximumWeeklyIncrease {
                    result.append(.weeklyIncrease(week: start, fraction: increase))
                }
            }
            previousMinutes = Double(total)
            previousIndex = index
        }
        if let race = raceDay(pending, targetDate: targetDate, today: today),
           let share = taperShare(pending, recorded: recorded, race: race, today: today, calendar: calendar),
           share > 1 - settings.minimumTaperReduction {
            result.append(.missingTaper(race: race))
        }
        return result
    }

    private static func baselineMinutes(_ runs: [RunActivity], today: CalendarDay, calendar: Calendar) -> Double? {
        let start = today.adding(days: -7, calendar: calendar).startDate(in: calendar)
        let end = today.startDate(in: calendar)
        let durations = RunDeduplication.removingDuplicates(runs.filter { $0.startedAt >= start && $0.startedAt < end })
            .map(\.durationSeconds)
        guard !durations.isEmpty, durations.allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }
        let minutes = durations.reduce(0, +) / 60
        return minutes.isFinite && minutes > 0 ? minutes : nil
    }

    private static func isHard(_ run: PlannedRun) -> Bool {
        [.intervals, .tempo, .threshold].contains(run.purpose)
    }

    /// The repetitions when their length is known, otherwise the session without warm-up and cool-down.
    private static func hardMinutes(_ run: PlannedRun) -> Int {
        let total = run.durationMinutes ?? 0
        if let repetitions = run.prescription?.repetitions, let seconds = run.prescription?.workSeconds {
            return min(total, repetitions * seconds / 60)
        }
        let easy = (run.prescription?.warmUpMinutes ?? 0) + (run.prescription?.coolDownMinutes ?? 0)
        return max(0, total - easy)
    }

    private static func raceDay(_ runs: [PlannedRun], targetDate: CalendarDay?, today: CalendarDay) -> CalendarDay? {
        let primary = runs.filter { $0.purpose == .race && $0.racePriority != .secondary }.map(\.day).min()
        return primary ?? targetDate.flatMap { $0 >= today ? $0 : nil }
    }

    /// Running time of the seven days before the race over the weekly average of the 14 days before: recorded time
    /// before today, planned time from today. Without a known baseline there is nothing to compare, so no finding.
    private static func taperShare(
        _ planned: [PlannedRun], recorded: [RunActivity], race: CalendarDay, today: CalendarDay, calendar: Calendar
    ) -> Double? {
        let taperStart = race.adding(days: -7, calendar: calendar)
        let baselineStart = race.adding(days: -21, calendar: calendar)
        let past = RunDeduplication.removingDuplicates(recorded).map {
            (day: CalendarDay($0.startedAt, calendar: calendar), minutes: $0.durationSeconds / 60)
        }.filter { $0.day < today }
        // No recorded run at all is an unread history, not two weeks without running.
        if baselineStart < today, past.isEmpty { return nil }
        let ahead = planned.filter { $0.day >= baselineStart && $0.day < race && $0.purpose != .race }
        guard ahead.allSatisfy({ $0.durationMinutes != nil }) else { return nil }
        let all = past + ahead.map { (day: $0.day, minutes: Double($0.durationMinutes ?? 0)) }
        let total = { (from: CalendarDay, end: CalendarDay) in
            all.filter { $0.day >= from && $0.day < end }.reduce(0) { $0 + $1.minutes }
        }
        let usual = total(baselineStart, taperStart) / 2
        return usual > 0 ? total(taperStart, race) / usual : nil
    }

    private static func days(from start: CalendarDay, to end: CalendarDay, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: start.startDate(in: calendar), to: end.startDate(in: calendar)).day ?? 0
    }
}
