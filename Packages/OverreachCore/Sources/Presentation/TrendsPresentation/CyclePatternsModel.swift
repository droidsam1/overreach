import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

/// The "Your patterns" screen: what the days before the period looked like next to other days, per outcome
/// (`cycle-personal-patterns`). It shows only results two reviews agree on, and changes no target.
@MainActor
@Observable
public final class CyclePatternsModel {
    /// What the patterns are read with, besides the cycle log and the profile.
    public struct Training: Sendable {
        let loader: TrainingRecordLoader
        let runChoices: @MainActor () -> [RunMatchPair: RunMatchChoice]
        let cachedRunWeather: @Sendable (RunActivity) async -> WeatherHour?

        public init(
            loader: TrainingRecordLoader,
            runChoices: @escaping @MainActor () -> [RunMatchPair: RunMatchChoice] = { [:] },
            cachedRunWeather: @escaping @Sendable (RunActivity) async -> WeatherHour? = { _ in nil }
        ) {
            self.loader = loader
            self.runChoices = runChoices
            self.cachedRunWeather = cachedRunWeather
        }
    }

    public struct Row: Identifiable, Equatable, Sendable {
        public let id: String
        public let name: String
        /// The estimate and its spread.
        public let estimate: String?
        /// Cycles behind it.
        public let count: String?
        /// Set for the outcomes never labelled a difference.
        public let exploratory: String?
    }

    public struct Group: Identifiable, Equatable, Sendable {
        public let id: String
        public let title: String
        public let rows: [Row]
    }

    public struct Screen: Equatable, Sendable {
        /// Difference, probably no meaningful difference, cannot tell yet; only those with a row.
        public let groups: [Group]
        /// Outcomes without a result that two reviews agree on.
        public let pending: String?
    }

    public enum State: Equatable, Sendable {
        case loading
        case trackingOff
        case notNaturalCycle(String)
        case notEnough(String)
        case ready(Screen)
        case failed(String)
    }

    /// Complete cycles before a first result can be shown: the second review.
    public static let minimumCycles = CyclePattern.firstReviews[1]

    public private(set) var state: State = .loading
    public var comparison: String {
        L10n.format(
            "The {1} days before a period compared with your other non-bleeding days, allowing for training, "
                + "sleep and time. It changes no target.", CycleContrasts.windowDays
        )
    }
    public var evidence: String { L10n.format("Evidence: {1}", CycleContrasts.evidence.level.displayName) }
    public var disclaimer: String { HealthAdviceText.disclaimer }

    private let training: Training
    private let profiles: any ProfileRepository
    private let calendar: Calendar
    private let locale: Locale
    private let now: @Sendable () -> Date
    private var loads = 0

    public init(
        training: Training, profiles: any ProfileRepository, calendar: Calendar = .current,
        locale: Locale = .current, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.training = training
        self.profiles = profiles
        self.calendar = calendar
        self.locale = locale
        self.now = now
    }

    public func load() async {
        loads += 1
        let load = loads
        let result = await read()
        // A slower, older load must not replace a newer one.
        guard load == loads, !Task.isCancelled else { return }
        state = result
    }

    private func read() async -> State {
        let failed = State.failed(
            L10n.text("Some of your records could not be read, so no pattern is concluded.")
        )
        guard let profile = try? await profiles.profile() else { return failed }
        guard profile.cycleTracking != .off, profile.sex != .male else { return .trackingOff }
        guard profile.tracksNaturalCycle, !profile.isPregnantOrBreastfeeding else {
            return .notNaturalCycle(L10n.text("Patterns are read only in a natural cycle."))
        }
        guard let history = await training.loader.cyclePatternHistory(
            profile: profile, now: now(), runChoices: training.runChoices(), calendar: calendar,
            cachedRunWeather: training.cachedRunWeather
        ) else { return failed }
        return state(of: await history.patterns(calendar: calendar))
    }

    private func state(of patterns: [CyclePattern.Pattern]) -> State {
        let cycles = patterns.map(\.cycles).max() ?? 0
        guard cycles >= Self.minimumCycles || patterns.contains(where: { $0.shown != nil }) else {
            return .notEnough(L10n.format(
                "A pattern needs at least {1} complete cycles with records both before the period and on other days. "
                    + "So far: {2}.", Self.minimumCycles, cycles
            ))
        }
        let groups = [CyclePattern.Result.difference, .noMeaningfulDifference, .cannotTell].compactMap { result in
            let rows = patterns.filter { $0.shown == result }.map { row($0) }
            return rows.isEmpty ? nil : Group(id: result.rawValue, title: title(result), rows: rows)
        }
        let pending = patterns.filter { $0.shown == nil }.map { name($0.outcome) }
        return .ready(Screen(
            groups: groups,
            pending: pending.isEmpty
                ? nil : L10n.format("No result yet: {1}", pending.joined(separator: ", "))
        ))
    }

    /// The numbers are those of the latest review, which the shown result rests on.
    private func row(_ pattern: CyclePattern.Pattern) -> Row {
        let estimate = pattern.reviews.last?.estimate
        return Row(
            id: pattern.outcome.rawValue, name: name(pattern.outcome),
            estimate: estimate.map {
                L10n.format(
                    "Before the period minus other days: {1} (spread ±{2})",
                    amount($0.effect, of: pattern.outcome, signed: true),
                    amount($0.spread, of: pattern.outcome, signed: false)
                )
            },
            count: estimate.map { L10n.format("Cycles compared: {1}", $0.cycles) },
            exploratory: CyclePattern.isExploratory(pattern.outcome)
                ? L10n.text("Exploratory: never labelled a difference.") : nil
        )
    }

    private func title(_ result: CyclePattern.Result) -> String {
        switch result {
        case .difference: L10n.text("Difference")
        case .noMeaningfulDifference: L10n.text("Probably no meaningful difference")
        case .cannotTell: L10n.text("Cannot tell yet")
        }
    }

    private func name(_ outcome: CycleContrasts.Outcome) -> String {
        switch outcome {
        case .liftingRPE: L10n.text("Lifting effort (RPE)")
        case .reps: L10n.text("Reps at the same load")
        case .runHeartRate: L10n.text("Heart rate on runs")
        case .restingHeartRate: L10n.text("Resting heart rate")
        case .symptomSeverity: L10n.text("Symptom severity")
        case .sleep: L10n.text("Sleep duration")
        case .hrv: L10n.text("Heart rate variability")
        }
    }

    private func amount(_ value: Double, of outcome: CycleContrasts.Outcome, signed: Bool) -> String {
        let digits = switch outcome {
        case .liftingRPE, .reps, .runHeartRate, .restingHeartRate, .symptomSeverity: 1
        case .sleep, .hrv: 0
        }
        // A value that rounds to zero takes no sign.
        let number = value.formatted(
            .number.precision(.fractionLength(digits))
                .sign(strategy: signed ? .always(includingZero: false) : .automatic).locale(locale)
        )
        return switch outcome {
        case .liftingRPE: L10n.format("{1} RPE", number)
        case .reps: L10n.format("{1} reps", number)
        case .runHeartRate, .restingHeartRate: L10n.format("{1} bpm", number)
        case .symptomSeverity: L10n.format("{1} severity steps", number)
        case .sleep: L10n.format("{1} min", number)
        // 100 × ln(ms) differences read as percentages.
        case .hrv: number + " %"
        }
    }
}
