import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

/// Cycle history: each section appears only with enough data.
@MainActor
@Observable
public final class CycleHistoryModel {
    public struct Cycle: Equatable, Sendable, Identifiable {
        /// The first day of its period.
        public let id: CalendarDay
        public let start: String
        /// The same day without the year, short enough to label its bar.
        public let axisLabel: String
        public let days: Int
        /// Days of its period.
        public let bleedingDays: Int
        /// Its length and period in words.
        public let detail: String
        /// Why its length is left out of the estimate and regularity.
        public let exclusion: String?
    }

    public struct SymptomCount: Equatable, Sendable {
        public let name: String
        public let days: Int
    }

    public struct Statistics: Equatable, Sendable {
        public let regularity: String?
        public let regularityReasons: [String]
        /// Shown beside the label; `nil` without one.
        public let regularityEvidence: String?
        /// Complete cycles, oldest first.
        public let cycles: [Cycle]
        /// What the bars show, in words; `nil` without cycles.
        public let chartSummary: String?
        public let medianCycleLength: String?
        public let medianBleedingLength: String?
        /// How often the real length fell inside the estimated range.
        public let rangeHits: String?
        /// Logged days with each symptom.
        public let symptoms: [SymptomCount]
        public let notice: String?
        /// Why there is nothing to show yet.
        public let emptyText: String

        /// The latest cycles, as many as the bars fit.
        public var bars: [Cycle] { Array(cycles.suffix(CycleHistoryModel.maximumBars)) }
        public var longestBar: Int { bars.map(\.days).max() ?? 0 }
        public var isEmpty: Bool { cycles.isEmpty && symptoms.isEmpty }
    }

    public enum State: Equatable, Sendable {
        case loading
        case trackingOff
        case ready(Statistics)
        case failed(String)
    }

    /// Display choice: more bars than this are unreadable on a phone.
    nonisolated static let maximumBars = 12

    public private(set) var state: State = .loading
    public var disclaimer: String { HealthAdviceText.disclaimer }

    private let cycle: any CycleSource
    private let logs: any CycleLogRepository
    private let profiles: any ProfileRepository
    private let calendar: Calendar
    private let locale: Locale
    private let now: @Sendable () -> Date
    private var loads = 0

    public init(
        cycle: any CycleSource, logs: any CycleLogRepository, profiles: any ProfileRepository,
        calendar: Calendar = .current, locale: Locale = .current, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.cycle = cycle
        self.logs = logs
        self.profiles = profiles
        self.calendar = calendar
        self.locale = locale
        self.now = now
    }

    public func load() async {
        loads += 1
        let load = loads
        let result: State
        do {
            let record = try await CycleRecord.load(
                cycle: cycle, logs: logs, profiles: profiles,
                today: CalendarDay(now(), calendar: calendar), calendar: calendar
            )
            result = record.map { .ready(statistics($0)) } ?? .trackingOff
        } catch is CancellationError {
            return
        } catch {
            result = .failed(L10n.text("Could not load your cycle log."))
        }
        guard load == loads, !Task.isCancelled else { return }
        state = result
    }

    private func statistics(_ record: CycleRecord) -> Statistics {
        let history = record.history(calendar: calendar)
        // Lengths, hits and regularity describe a natural cycle only.
        let natural = record.isNaturalCycle
        let cycles = natural ? cycles(history) : []
        let usable = natural ? history.recent.filter(\.isUsable) : []
        let usableStarts = Set(usable.map(\.start))
        let score = NextPeriodPrediction.score(history: history, birthYear: record.profile.birthYear)
        let (regularity, reasons) = regularity(record, history: history)
        // Only a label is a claim; "appears after…" is not.
        let labelled = usable.count >= CycleRegularity.minimumLengths && regularity != nil
        return Statistics(
            regularity: regularity, regularityReasons: reasons,
            regularityEvidence: labelled
                ? L10n.format("Evidence: {1}", CycleRegularity.evidence.level.displayName) : nil,
            cycles: cycles, chartSummary: chartSummary(Array(cycles.suffix(Self.maximumBars))),
            medianCycleLength: median(usable.map(\.days)).map {
                usable.count == 1
                    ? L10n.format("Median cycle: {1} days, from 1 cycle", $0)
                    : L10n.format("Median cycle: {1} days, from {2} cycles", $0, usable.count)
            },
            medianBleedingLength: median(cycles.filter { usableStarts.contains($0.id) }.map(\.bleedingDays)).map {
                $0 == "1" ? L10n.text("Median period: 1 day") : L10n.format("Median period: {1} days", $0)
            },
            rangeHits: natural ? rangeHits(score) : nil,
            symptoms: symptomCounts(history.logs),
            notice: record.reading.isComplete
                ? nil : L10n.text("Apple Health could not be read, so nothing is estimated from your periods."),
            emptyText: natural
                ? L10n.text("History appears after one complete cycle or a logged symptom.")
                : L10n.text("Cycle lengths are shown only for a natural cycle. Logged symptoms appear here.")
        )
    }

    private func rangeHits(_ score: NextPeriodPrediction.Score) -> String? {
        switch score.scored {
        case 0: nil
        case 1: L10n.format("Within the estimated range: {1} of 1 cycle", score.recentHits)
        default: L10n.format("Within the estimated range: {1} of {2} cycles", score.recentHits, score.scored)
        }
    }

    private func chartSummary(_ cycles: [Cycle]) -> String? {
        let lengths = cycles.map(\.days)
        guard let shortest = lengths.min(), let longest = lengths.max(), let latest = lengths.last else { return nil }
        var parts = [
            cycles.count == 1
                ? L10n.format("Length of 1 cycle: {1} days.", latest)
                : L10n.format(
                    "Lengths of {1} cycles, from {2} to {3} days. Latest: {4} days.",
                    cycles.count, shortest, longest, latest
                )
        ]
        let leftOut = cycles.filter { $0.exclusion != nil }.map { "\($0.start): \($0.days)" }
        if !leftOut.isEmpty { parts.append(L10n.format("Left out: {1}", leftOut.formatted(.list(type: .and)))) }
        return parts.joined(separator: " ")
    }

    private func detail(days: Int, bleedingDays: Int) -> String {
        bleedingDays == 1
            ? L10n.format("{1} days, period of 1 day", days)
            : L10n.format("{1} days, period of {2} days", days, bleedingDays)
    }

    private func cycles(_ history: CycleHistory) -> [Cycle] {
        let dates = CycleDateText(calendar: calendar, locale: locale)
        let bleeding = Set(history.events.map(\.day))
        return history.lengths.map { length in
            var day = length.start
            var count = 0
            while bleeding.contains(day) && day < length.end {
                count += 1
                day = day.adding(days: 1, calendar: calendar)
            }
            let exclusion: String? =
                if length.isUsable {
                    nil
                } else if length.answer == .missedLog {
                    L10n.text("Left out: a period was not logged")
                } else {
                    L10n.text("Left out: a period may not have been logged")
                }
            return Cycle(
                id: length.start, start: dates(length.start), axisLabel: dates.dayAndMonth(length.start),
                days: length.days, bleedingDays: count,
                detail: detail(days: length.days, bleedingDays: count), exclusion: exclusion
            )
        }
    }

    /// May end in .5; `nil` without a value.
    private func median(_ values: [Int]) -> String? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        let median = sorted.count.isMultiple(of: 2)
            ? Double(sorted[middle - 1] + sorted[middle]) / 2 : Double(sorted[middle])
        return median.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }

    private func regularity(_ record: CycleRecord, history: CycleHistory) -> (String?, [String]) {
        let summary = CycleRegularity.assess(
            history: history, birthYear: record.profile.birthYear, mode: record.profile.cycleTracking,
            pregnancyOrBreastfeeding: record.profile.isPregnantOrBreastfeeding, calendar: calendar
        )
        let referral = record.referral(calendar: calendar)
        switch summary {
        case .regular:
            // Never "regular" beside a referral.
            let referred = !referral.urgent.isEmpty || !referral.discussion.isEmpty
            return (referred ? nil : L10n.text("Regular cycles"), [])
        case .irregular(let reasons):
            // Only variation is irregularity: lengths or bleeding out of range are not.
            let title = reasons.contains(.variableLength)
                ? L10n.text("Irregular cycles") : L10n.text("Outside the usual range")
            return (title, reasons.map(text))
        case .notEnoughData:
            let text = record.reading.isComplete
                ? L10n.format(
                    "Regularity appears after {1} complete cycles that are not left out.",
                    CycleRegularity.minimumLengths
                ) : nil
            return (text, [])
        case .notApplicable:
            return (nil, [])
        }
    }

    private func text(_ reason: CycleRegularity.Reason) -> String {
        switch reason {
        case .lengthOutOfRange:
            L10n.format(
                "Some cycles were outside {1} to {2} days.",
                CycleRegularity.regularLengths.lowerBound, CycleRegularity.regularLengths.upperBound
            )
        case .variableLength: L10n.text("Cycle lengths varied a lot.")
        case .longBleeding:
            L10n.format("Some bleeding lasted more than {1} days.", CycleRegularity.maximumBleedingDays)
        }
    }

    private func symptomCounts(_ logs: [CycleDayLog]) -> [SymptomCount] {
        CycleLogModel.Symptom.allCases.compactMap { symptom in
            let days = logs.filter { ($0.symptoms?[keyPath: symptom.keyPath] ?? 0) > 0 }.count
            return days > 0 ? SymptomCount(name: symptom.name, days: days) : nil
        }
    }
}
