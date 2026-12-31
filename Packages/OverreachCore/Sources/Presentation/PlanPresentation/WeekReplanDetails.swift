import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

public struct WeekReplanDetails: Sendable {
    public struct ChangeRow: Identifiable, Sendable {
        public let id: HybridCalendarRow.ID
        public let before: String
        public let after: String
        public let reason: ExplainedLine
    }

    public struct MissedRow: Identifiable, Sendable {
        public let id: HybridCalendarRow.ID
        public let session: String
        public let reason: ExplainedLine
    }

    let review: WeekReplanReview
    public var isReadOnly: Bool { changes.isEmpty }
    public let leadingReason: String
    public let changes: [ChangeRow]
    public let missed: [MissedRow]
    public let disclaimer: String?
    public let requiresEasierChoice: Bool
    public let effortNotes: [String]
    public let preview: WeekReplanPreview

    init(review: WeekReplanReview, routines: [Routine], calendar: Calendar) {
        preview = WeekReplanPreview(proposal: review.proposal, original: review.originalGoal,
                                    routines: routines, calendar: calendar)
        self.review = review
        let proposal = review.proposal
        requiresEasierChoice = proposal.requiresEasierChoice
        effortNotes = proposal.effortReviews.flatMap { item -> [String] in
            var notes: [String] = []
            if item.raceWeek {
                if let gap = item.daysSinceRun {
                    notes.append(L10n.format("{1} days since the last recorded run.", gap))
                } else {
                    notes.append(L10n.text("Recent running history is unavailable."))
                }
                if let minutes = item.comparableMinutes {
                    notes.append(L10n.format("Comparable hard run: {1} min.", minutes))
                } else {
                    notes.append(L10n.text(
                        "Comparable effort is unknown. Review an easier option or leave the session out."
                    ))
                }
            }
            if let difference = item.minuteDifference, let replaced = item.replacedMinutes,
               let proposed = item.proposedMinutes {
                notes.append(L10n.format("Replacing {1} min with {2} min ({3} min difference).",
                                         replaced, proposed, difference))
            }
            return notes
        }
        let originalGoal = review.originalGoal
        let dates = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday().month().day()
        let names = Dictionary(routines.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let before = ScheduleText(
            runs: originalGoal.scheduledRuns, strength: originalGoal.scheduledStrength, dates: dates, names: names
        )
        let displayedRuns = proposal.requiresEasierChoice
            ? proposal.easierApplied(to: originalGoal).scheduledRuns : proposal.runs
        let after = ScheduleText(runs: displayedRuns, strength: proposal.strength, dates: dates, names: names)
        leadingReason = proposal.changes.isEmpty
            ? L10n.text("Missed sessions stay missed because no suitable day is available.")
            : WeekReplanText.leadingReason(proposal)
        changes = proposal.changes.compactMap { change in
            let id: HybridCalendarRow.ID = switch change {
            case let .moveRun(id, _, _), let .easeRun(id, _, _, _), let .postponeRun(id, _): .run(id)
            case let .moveStrength(id, _, _, _): .strength(id)
            }
            guard let before = before.session(id), let after = after.session(id),
                  let reason = proposal.reasons[change] else { return nil }
            let evidence = reason == .missedKeySession ? WeekReplanner.missedSessionEvidence : WeekReplanner.evidence
            return ChangeRow(
                id: id, before: before, after: after,
                reason: ExplainedLine(text: WeekReplanText.text(for: reason), evidence: evidence)
            )
        }
        missed = proposal.notMadeUp.compactMap { reason in
            guard case let .notMadeUp(id, _, _) = reason else { return nil }
            let rowID: HybridCalendarRow.ID = before.runs[id] != nil ? .run(id) : .strength(id)
            guard let session = before.session(rowID) else { return nil }
            return MissedRow(
                id: rowID, session: session,
                reason: ExplainedLine(
                    text: WeekReplanText.text(for: reason), evidence: WeekReplanner.missedSessionEvidence
                )
            )
        }
        disclaimer = proposal.effortReviews.contains { $0.raceWeek } || proposal.triggers.contains { trigger in
            switch trigger {
            case .lowReadiness, .illnessEnded: true
            case .missedRun, .missedStrength: false
            }
        } ? HealthAdviceText.disclaimer : nil
    }
}

private struct ScheduleText {
    let runs: [UUID: PlannedRun]
    let strength: [UUID: PlannedStrength]
    let dates: Date.FormatStyle
    let names: [UUID: String]

    init(runs: [PlannedRun], strength: [PlannedStrength], dates: Date.FormatStyle, names: [UUID: String]) {
        self.runs = Dictionary(runs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.strength = Dictionary(strength.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.dates = dates
        self.names = names
    }

    func session(_ id: HybridCalendarRow.ID) -> String? {
        switch id {
        case let .run(id):
            guard let run = runs[id] else { return nil }
            if run.isPostponed { return L10n.text("Postponed") }
            let name = run.purpose.displayName
            let when = run.day.startDate(in: dates.calendar).formatted(dates)
            let details = run.durationMinutes.map { L10n.format("{1} min", $0) }
                ?? run.distanceMeters.map { Format().number(Double($0) / 1_000, maxFractionDigits: 2) + " km" }
            return [name, when, details].compactMap { $0 }.joined(separator: " · ")
        case let .strength(id):
            guard let entry = strength[id] else { return nil }
            let name = entry.routineID.flatMap { names[$0] } ?? L10n.text("Strength")
            return name + " · " + entry.day.startDate(in: dates.calendar).formatted(dates)
        }
    }
}
