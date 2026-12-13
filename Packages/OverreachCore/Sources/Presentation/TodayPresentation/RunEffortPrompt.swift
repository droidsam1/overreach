import Domain
import Foundation
import PresentationKit

/// Optional CR-10 answer for a completed run, independent of whether the athlete has a running goal.
public struct RunEffortPrompt: Identifiable, Hashable, Sendable {
    public var id: String { report.source.rawValue + "/" + report.activityID }
    public let report: RunEffortReport
    public let summary: String

    static func next(
        runs: [RunActivity], reports: [RunEffortReport], now: Date, calendar: Calendar, format: Format
    ) -> Self? {
        let earliest = CalendarDay(now, calendar: calendar).adding(days: -1, calendar: calendar).startDate(in: calendar)
        let candidates = RunDeduplication.removingDuplicates(runs).filter {
            $0.startedAt >= earliest && $0.durationSeconds.isFinite && $0.durationSeconds > 0
                && $0.startedAt.addingTimeInterval($0.durationSeconds) <= now
        }.sorted { $0.startedAt > $1.startedAt }
        let answered = Set(reports.filter { $0.validRPE != nil || $0.skipped == true }
            .compactMap { $0.matchingIndex(in: candidates) })
        guard let index = candidates.indices.first(where: { !answered.contains($0) }) else { return nil }
        let run = candidates[index]
        let distance = run.distanceMeters.isFinite && run.distanceMeters > 0
            ? format.number(run.distanceMeters / 1_000, maxFractionDigits: 2) + " km" : nil
        let day = run.startedAt.formatted(
            Date.FormatStyle(locale: format.locale, calendar: calendar, timeZone: calendar.timeZone)
                .weekday(.wide).hour().minute())
        return Self(report: RunEffortReport(run), summary: [distance, day].compactMap { $0 }.joined(separator: " · "))
    }
}

/// A selected run-effort response that can be submitted again after a temporary save failure.
public struct RunEffortAnswer: Equatable, Sendable {
    public let rating: Double?
    public let protocolName: String?
    public let conditionsComparable: Bool
    public let progressionComparable: Bool

    public init(rating: Double?, protocolName: String?, conditionsComparable: Bool,
                progressionComparable: Bool) {
        self.rating = rating
        self.protocolName = protocolName
        self.conditionsComparable = conditionsComparable
        self.progressionComparable = progressionComparable
    }

    @MainActor
    public func submit(to answer: (Double?, String?, Bool, Bool) -> Void) {
        answer(rating, protocolName, conditionsComparable, progressionComparable)
    }
}
