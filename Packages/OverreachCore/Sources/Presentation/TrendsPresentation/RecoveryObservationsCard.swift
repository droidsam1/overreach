import Domain
import Foundation
import PresentationKit
import TrainingServices

/// The optional "Personal observations" detail under Recovery. `lines` are in the order VoiceOver reads them.
public struct RecoveryObservationsCard: Hashable, Sendable {
    public struct Entry: Hashable, Sendable, Identifiable {
        public let id: String
        public let title: String
        public let lines: [String]
    }

    public let title: String
    /// The dates compared and when the next ones are.
    public let period: String
    public let entries: [Entry]
    public let limitation: String
    public let evidence: String

    public init(_ observations: RetrospectiveObservations, format: Format, calendar: Calendar) {
        let text = ObservationText(format: format, calendar: calendar)
        title = L10n.text("Personal observations")
        period = L10n.format(
            "Compares {1} to {2}, from the last full quarter. Newer records are still being collected for {3}.",
            text.date(observations.window.first), text.date(observations.window.last),
            text.date(observations.window.nextUpdate)
        )
        entries = observations.entries.map { entry in
            Entry(id: entry.series.rawValue, title: text.title(entry.series), lines: text.lines(entry))
        }
        limitation = L10n.text(
            "These describe your own past records. A difference shown here may still be chance, and its "
                + "uncertainty was not formally estimated. They do not show cause, predict a session, diagnose "
                + "anything or change your training advice. Time of day is not matched."
        )
        evidence = L10n.format("Evidence: {1}", RetrospectiveObservations.evidence.level.displayName)
    }
}

private struct ObservationText {
    let format: Format
    let calendar: Calendar

    func title(_ series: RetrospectiveObservations.Series) -> String {
        switch series {
        case .lifting: L10n.text("Lifting after short sleep")
        case .running: L10n.text("Running after short sleep")
        case .recovery: L10n.text("Overnight HRV after training")
        }
    }

    func lines(_ entry: RetrospectiveObservations.Entry) -> [String] {
        switch entry.outcome {
        case let .absent(absence):
            [reason(absence, series: entry.series)] + skippedLines(absence)
        case let .observed(findings):
            findings.flatMap { finding in
                [
                    meaning(finding.measure),
                    line(finding.earlier, measure: finding.measure, isRecent: false),
                    line(finding.recent, measure: finding.measure, isRecent: true)
                ]
            }
        }
    }

    private func meaning(_ measure: RetrospectiveObservations.Measure) -> String {
        switch measure {
        case .liftingReps:
            L10n.text("First working set reps after nights under 6 hours, minus after 7 hours or more.")
        case .runningSpeed:
            L10n.text("Speed at a similar effort rating after nights under 6 hours, minus after 7 hours or more.")
        case .hrvAfterRuns:
            L10n.text("Next-night HRV change after familiar runs, minus the change after rest.")
        case .hrvAfterHeavyLegs:
            L10n.text("Next-night HRV change after heavy leg training, minus the change after rest.")
        }
    }

    private func line(
        _ period: RetrospectiveObservations.Period, measure: RetrospectiveObservations.Measure, isRecent: Bool
    ) -> String {
        let first = date(period.dates.lowerBound), last = date(period.dates.upperBound)
        let pairs = format.number(Double(period.pairs), maxFractionDigits: 0)
        let median = value(period.median, measure)
        let low = value(period.spread.lowerBound, measure), high = value(period.spread.upperBound, measure)
        return switch (measure, isRecent) {
        case (.hrvAfterRuns, false), (.hrvAfterHeavyLegs, false):
            L10n.format(
                "Earlier, {1} to {2}: {3} matched pairs, median {4}, middle half {5} to {6}.",
                first, last, pairs, median, low, high
            )
        case (.hrvAfterRuns, true), (.hrvAfterHeavyLegs, true):
            L10n.format(
                "Recent, {1} to {2}: {3} matched pairs, median {4}, middle half {5} to {6}.",
                first, last, pairs, median, low, high
            )
        case (_, false):
            L10n.format(
                "Earlier, {1} to {2}: {3} matched pairs, median {4}, range {5} to {6}.",
                first, last, pairs, median, low, high
            )
        case (_, true):
            L10n.format(
                "Recent, {1} to {2}: {3} matched pairs, median {4}, range {5} to {6}.",
                first, last, pairs, median, low, high
            )
        }
    }

    private func value(_ raw: Double, _ measure: RetrospectiveObservations.Measure) -> String {
        let amount = measure == .runningSpeed ? raw * 3.6 : raw
        let number = amount.formatted(
            .number.precision(.fractionLength(0...1)).sign(strategy: .always(includingZero: false))
                .locale(format.locale)
        )
        return switch measure {
        case .liftingReps: L10n.format("{1} reps", number)
        case .runningSpeed: L10n.format("{1} km/h", number)
        case .hrvAfterRuns, .hrvAfterHeavyLegs: L10n.format("{1} percentage points", number)
        }
    }

    func date(_ day: CalendarDay) -> String {
        var style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(format.locale)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return day.startDate(in: calendar).formatted(style)
    }

    private func reason(
        _ absence: RetrospectiveObservations.Absence, series: RetrospectiveObservations.Series
    ) -> String {
        switch absence {
        case .readFailed: L10n.text("Not shown: some records could not be read, so nothing was compared.")
        case .noHistory: noHistory(series)
        case .cyclePhase:
            L10n.text("Not shown: cycle phase is not confirmed for each run, so runs cannot be matched.")
        case .noSleepTimes: L10n.text("Not shown: no nights in these dates have recorded sleep times.")
        case .inconsistent:
            L10n.text("Not shown: no difference was large and consistent enough in both periods to show.")
        case let .tooFewPairs(earlier?, recent?, _):
            L10n.format(
                "Not shown: {1} earlier and {2} recent matched pairs. At least 12 and 6 are needed.",
                String(earlier), String(recent)
            )
        case .tooFewPairs:
            L10n.text("Not shown: not enough matched pairs. At least 12 earlier and 6 recent ones are needed.")
        case .contextNotRecorded: missingContext(series)
        }
    }

    private func skippedLines(_ absence: RetrospectiveObservations.Absence) -> [String] {
        guard case let .tooFewPairs(_, _, skipped) = absence else { return [] }
        return RetrospectiveObservations.SkipReason.allCases.compactMap { reason in
            skipped[reason].map { line(reason, count: String($0)) }
        }
    }

    private func line(_ reason: RetrospectiveObservations.SkipReason, count: String) -> String {
        switch reason {
        case .noTemperature, .noCheckIn, .checkInRuledOut, .painReported, .painUnknown, .trainedEarlier:
            missingInput(reason, count: count)
        case .noSleepReading, .otherSleepSource, .implausibleNight, .sleepBetween: night(reason, count: count)
        case .paused: L10n.format("Runs with pauses, walking or standing: {1}.", count)
        case .hot: L10n.format("Runs in heat: {1}.", count)
        case .tooShort: L10n.format("Runs under 10 minutes or 1 km, or without a full duration: {1}.", count)
        case .otherRunType: L10n.format("Races, time trials and other kinds of run: {1}.", count)
        case .unfamiliar: L10n.format("First recordings of a route, used only to make it familiar: {1}.", count)
        case .unmatched: L10n.format("Runs without a comparable partner within 14 days: {1}.", count)
        }
    }

    private func night(_ reason: RetrospectiveObservations.SkipReason, count: String) -> String {
        switch reason {
        case .noSleepReading: L10n.format("Runs without a recorded night before them: {1}.", count)
        case .otherSleepSource:
            L10n.format("Runs after a night recorded by another source, which is not mixed in: {1}.", count)
        case .implausibleNight: L10n.format("Runs after a night with an implausible sleep duration: {1}.", count)
        default: L10n.format("Runs after 6 to 7 hours of sleep, between the two groups: {1}.", count)
        }
    }

    private func missingInput(_ reason: RetrospectiveObservations.SkipReason, count: String) -> String {
        switch reason {
        case .noTemperature:
            L10n.format(
                "Runs without a stored temperature: {1}. Outdoor runs need one, "
                    + "and outdoor Apple Health runs never get it.",
                count
            )
        case .noCheckIn: L10n.format("Runs on days without a check-in: {1}.", count)
        case .painReported: L10n.format("Runs with reported pain: {1}.", count)
        case .painUnknown:
            L10n.format("Runs older than the oldest stored pain answer, so pain is unknown: {1}.", count)
        case .trainedEarlier: L10n.format("Runs after other training that day: {1}.", count)
        default:
            L10n.format(
                "Runs ruled out by that day's check-in (illness, pain, warning signs, stress or another cause): {1}.",
                count
            )
        }
    }

    private func noHistory(_ series: RetrospectiveObservations.Series) -> String {
        switch series {
        case .lifting: L10n.text("Not shown: there is no recorded lifting in these dates.")
        case .running: L10n.text("Not shown: there are no recorded runs in these dates.")
        case .recovery: L10n.text("Not shown: there is no recorded training in these dates.")
        }
    }

    private func missingContext(_ series: RetrospectiveObservations.Series) -> String {
        switch series {
        case .lifting:
            L10n.text(
                "Not shown: comparing needs your sets with their equipment, technique and training phase, "
                    + "which are not recorded yet."
            )
        case .running:
            L10n.text(
                "Not shown: no run in these dates has a route name, effort rating and both comparability answers."
            )
        case .recovery:
            L10n.text("Not shown: confirmed rest days and sleep opportunity are not recorded yet.")
        }
    }
}
