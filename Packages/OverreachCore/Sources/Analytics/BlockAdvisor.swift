import Domain
import Foundation

/// An optional draft block. A nil focus is planned low stress, never detected fatigue.
public struct PlannedBlock: Hashable, Sendable {
    public var focus: TrainingFocus?
    public var start: CalendarDay
    public var weeks: Int

    public var isTaper: Bool = false

    public var isDeload: Bool { focus == nil }
}

public enum BlockReason: Hashable, Sendable {
    /// Some volume-equated trials favor variation for 1RM; no required block calendar follows.
    case periodizationOptionalForStrength
    case continueIfEffective
    case declaredPlan
    /// For muscle growth, periodisation model matters little; volume and effort do. Change for variety or stalls.
    case periodizationOptionalForHypertrophy
    case blockLengthReached(weeks: Int)
    case stallsInBlock(lifts: Int)
    case peakForTargetDate(weeksLeft: Int)
    case balanceStrengthAndSize

    public var evidence: EvidenceReference {
        switch self {
        case .periodizationOptionalForStrength, .periodizationOptionalForHypertrophy:
            FocusEvidence.periodization
        case .blockLengthReached, .balanceStrengthAndSize, .declaredPlan, .peakForTargetDate:
            FocusEvidence.focusHeuristics
        case .continueIfEffective: FocusEvidence.periodization
        case .stallsInBlock: ProgressionEvidence.stallHeuristics
        }
    }
}

public struct BlockSuggestion: Hashable, Sendable {
    public var current: TrainingFocus?
    public var weeksInCurrent: Int
    public var next: TrainingFocus
    /// Weeks from now until the switch (0 = now).
    public var switchInWeeks: Int
    public var nextLengthWeeks: ClosedRange<Int>
    public var reasons: [BlockReason]

    /// A valid alternative, conditional on progression and recovery rather than inferred from missing data.
    public var continuation: TrainingFocus? { current }
    public var isTargetPreparation: Bool {
        reasons.contains { if case .peakForTargetDate = $0 { true } else { false } }
    }
}

/// Long-term view: infers past blocks from history, suggests when and to what to switch, and drafts a plan
/// for the coming months (up to a year or the goal's target date).
///
/// Evidence: variation may help 1RM in volume-equated trials, but progressive overload can also work
/// without periodization (Moesgaard 2022; ACSM 2026). Durations and templates are optional heuristics.
public enum BlockAdvisor {
    // MARK: Inferred history

    /// Groups training into weeks, takes each week's dominant focus, and merges consecutive equal weeks.
    public static func inferBlocks(sessions: [StrengthSession], calendar: Calendar = .current) -> [TrainingBlock] {
        inferBlocks(index: ExposureIndex(sessions: sessions), calendar: calendar)
    }

    /// Same as `inferBlocks(sessions:calendar:)`, reusing an index built once.
    public static func inferBlocks(index: ExposureIndex, calendar: Calendar = .current) -> [TrainingBlock] {
        let sorted = index.sessions
        guard let first = sorted.first else { return [] }
        let origin = calendar.startOfDay(for: first.startedAt)

        var weekly: [Int: [TrainingFocus]] = [:]
        for session in sorted {
            guard let focus = FocusClassifier.focus(of: session, index: index) else { continue }
            let days = calendar.dateComponents([.day], from: origin, to: session.startedAt).day ?? 0
            weekly[days / 7, default: []].append(focus)
        }

        var blocks: [TrainingBlock] = []
        for week in weekly.keys.sorted() {
            guard let focus = FocusClassifier.dominant(weekly[week] ?? []) else { continue }
            if let last = blocks.last, last.focus == focus { continue }
            let start = CalendarDay(origin, calendar: calendar).adding(days: week * 7, calendar: calendar)
            blocks.append(TrainingBlock(focus: focus, start: start, isDeclared: false))
        }
        return blocks
    }

    // MARK: Next block

    public static func suggestion(
        goal: TrainingGoal?,
        current: TrainingBlock?,
        today: CalendarDay,
        stalledLifts: Int = 0,
        calendar: Calendar = .current
    ) -> BlockSuggestion {
        let kind = goal?.kind ?? .general
        let weeksIn = current.map { weeks(from: $0.start, to: today, calendar: calendar) } ?? 0
        let focus = current?.focus

        if kind == .strength, let target = goal?.targetDate {
            let left = weeks(from: today, to: target, calendar: calendar)
            if left >= 0, left <= 5 {
                return BlockSuggestion(
                    current: focus, weeksInCurrent: weeksIn, next: .strength, switchInWeeks: 0,
                    nextLengthWeeks: max(1, left - 1)...max(1, left - 1),
                    reasons: [.peakForTargetDate(weeksLeft: left), .periodizationOptionalForStrength]
                )
            }
        }

        var optional = optionalSuggestion(kind: kind, focus: focus, weeksIn: weeksIn, stalledLifts: stalledLifts)
        if let current, current.isDeclared {
            optional.switchInWeeks = current.plannedWeeks.map { max(0, $0 - weeksIn) } ?? 0
            optional.reasons.removeAll { if case .blockLengthReached = $0 { true } else { false } }
            optional.reasons.append(.declaredPlan)
        }
        if focus != nil { optional.reasons.insert(.continueIfEffective, at: 0) }
        return optional
    }

    private static func optionalSuggestion(
        kind: TrainingGoal.Kind, focus: TrainingFocus?, weeksIn: Int, stalledLifts: Int
    ) -> BlockSuggestion {
        let stalls: [BlockReason] = stalledLifts >= 2 ? [.stallsInBlock(lifts: stalledLifts)] : []
        switch kind {
        case .strength:
            if focus == .strength {
                let due = weeksIn >= 5 || !stalls.isEmpty
                return BlockSuggestion(
                    current: focus, weeksInCurrent: weeksIn, next: .hypertrophy,
                    switchInWeeks: due ? 0 : 5 - weeksIn, nextLengthWeeks: 4...8,
                    reasons: reasons(.periodizationOptionalForStrength, due: due, weeksIn: weeksIn, stalls: stalls)
                )
            }
            let due = weeksIn >= 6 || !stalls.isEmpty
            return BlockSuggestion(
                current: focus, weeksInCurrent: weeksIn, next: .strength,
                switchInWeeks: due ? 0 : 6 - weeksIn, nextLengthWeeks: 3...6,
                reasons: reasons(.periodizationOptionalForStrength, due: due, weeksIn: weeksIn, stalls: stalls)
            )
        case .hypertrophy:
            if focus == .hypertrophy || focus == nil {
                let due = weeksIn >= 10 || !stalls.isEmpty
                return BlockSuggestion(
                    current: focus, weeksInCurrent: weeksIn, next: due ? .mixed : .hypertrophy,
                    switchInWeeks: due ? 0 : 10 - weeksIn, nextLengthWeeks: due ? 3...4 : 6...10,
                    reasons: [.periodizationOptionalForHypertrophy] + stalls
                )
            }
            return BlockSuggestion(
                current: focus, weeksInCurrent: weeksIn, next: .hypertrophy,
                switchInWeeks: weeksIn >= 4 ? 0 : 4 - weeksIn, nextLengthWeeks: 6...10,
                reasons: [.periodizationOptionalForHypertrophy]
            )
        case .general, .hybrid:
            let next: TrainingFocus = focus == .hypertrophy ? .strength : .hypertrophy
            let length = focus == .strength ? 4 : 6
            let due = weeksIn >= length || !stalls.isEmpty
            return BlockSuggestion(
                current: focus, weeksInCurrent: weeksIn, next: next,
                switchInWeeks: due ? 0 : length - weeksIn, nextLengthWeeks: next == .strength ? 3...5 : 4...8,
                reasons: reasons(.balanceStrengthAndSize, due: due, weeksIn: weeksIn, stalls: stalls)
            )
        }
    }

    // MARK: Forward plan

    /// Optional calendar template, not a fatigue assessment or a saved plan. Nil-focus weeks are planned
    /// low stress; the final week before a strength target is a competition taper. ADR-0036 governs reactive advice.
    public static func plan(
        goal: TrainingGoal?,
        current: TrainingBlock?,
        today: CalendarDay,
        horizonWeeks: Int = 52,
        recentlyDeloaded _: Bool = false,
        calendar: Calendar = .current
    ) -> [PlannedBlock] {
        let kind = goal?.kind ?? .general
        let template = cycle(for: kind)
        var blocks: [PlannedBlock] = []
        var cursor = today

        func append(_ focus: TrainingFocus?, _ weeks: Int, isTaper: Bool = false) {
            guard weeks > 0 else { return }
            if let last = blocks.last, last.focus == focus, last.isTaper == isTaper {
                blocks[blocks.count - 1].weeks += weeks  // merge consecutive blocks of the same kind
            } else {
                blocks.append(PlannedBlock(focus: focus, start: cursor, weeks: weeks, isTaper: isTaper))
            }
            cursor = cursor.adding(days: weeks * 7, calendar: calendar)
        }

        let first = suggestion(goal: goal, current: current, today: today, calendar: calendar)

        var horizon = horizonWeeks
        var peak: (target: CalendarDay, strengthWeeks: Int)?
        if kind == .strength, let target = goal?.targetDate {
            let left = weeks(from: today, to: target, calendar: calendar)
            if left > 0, left <= horizonWeeks {
                horizon = left
                peak = (target, min(4, max(0, left - 1)))
            }
        }

        let reserve = peak.map { $0.strengthWeeks + 1 } ?? 0
        if let focus = current?.focus {
            let remaining = max(0, horizon - reserve)
            // A declared duration takes precedence over an inferred template, within the available horizon.
            let continuation = current?.isDeclared == true && current?.plannedWeeks == nil
                ? remaining : first.switchInWeeks
            append(focus, min(remaining, max(0, continuation)))
        }
        // Calendar age never inserts an immediate fatigue deload. Recent recovery needs no extra transition.

        let rotation = rotated(template, startingAt: first.next)
        var index = 0
        while true {
            let used = weeks(from: today, to: cursor, calendar: calendar)
            let reserve = peak.map { $0.strengthWeeks + 1 } ?? 0
            let remaining = horizon - used - reserve
            guard remaining > 0 else { break }
            let (blockFocus, length) = rotation[index % rotation.count]
            var focus = blockFocus
            let blockWeeks = min(length, remaining)
            if peak != nil, blockWeeks == remaining, focus == .strength {
                focus = .mixed  // the peak block follows; don't stack two strength blocks
            }
            append(focus, blockWeeks)
            index += 1
        }
        if let peak {
            append(.strength, peak.strengthWeeks)
            append(nil, 1, isTaper: true)  // taper into the target date
        }
        return blocks
    }

    // MARK: Helpers

    private static func reasons(_ base: BlockReason, due: Bool, weeksIn: Int, stalls: [BlockReason]) -> [BlockReason] {
        var result = [base]
        if due, stalls.isEmpty { result.append(.blockLengthReached(weeks: weeksIn)) }
        return result + stalls
    }

    /// One cycle of the template for a goal: (focus or deload, weeks).
    private static func cycle(for kind: TrainingGoal.Kind) -> [(TrainingFocus?, Int)] {
        switch kind {
        case .strength: [(.hypertrophy, 6), (nil, 1), (.strength, 4), (nil, 1)]
        case .hypertrophy: [(.hypertrophy, 8), (nil, 1), (.mixed, 4), (nil, 1)]
        case .general, .hybrid: [(.hypertrophy, 6), (nil, 1), (.strength, 4), (nil, 1)]
        }
    }

    private static func rotated(
        _ template: [(TrainingFocus?, Int)], startingAt focus: TrainingFocus
    ) -> [(TrainingFocus?, Int)] {
        guard let start = template.firstIndex(where: { $0.0 == focus }) else { return template }
        return Array(template[start...] + template[..<start])
    }

    static func weeks(from start: CalendarDay, to end: CalendarDay, calendar: Calendar) -> Int {
        let from = start.startDate(in: calendar)
        let days = calendar.dateComponents([.day], from: from, to: end.startDate(in: calendar)).day ?? 0
        return days >= 0 ? days / 7 : -((-days + 6) / 7)
    }
}
