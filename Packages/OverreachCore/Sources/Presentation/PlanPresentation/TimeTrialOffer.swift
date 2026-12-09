import Analytics
import Domain
import Foundation
import PresentationKit

/// Suggests a 12-minute all-out run for paces when there is no race or time trial in the last 12 weeks, and lists the
/// recent runs the athlete can mark as one (ADR-0062). A suggestion only (ADR-0013).
public struct TimeTrialOffer: Hashable, Sendable {
    public struct Candidate: Identifiable, Hashable, Sendable {
        public let id: String
        /// Date, distance and time of the run.
        public let title: String
        let mark: RunMark
    }

    /// How to run the test.
    public let guide: ExplainedLine
    /// Recent runs of about 12 minutes, newest first. Empty: none to mark yet.
    public let candidates: [Candidate]
    /// Shown when `candidates` is empty.
    public let noCandidatesText: String

    init(candidates: [RunActivity], calendar: Calendar, date: (CalendarDay) -> String, format: Format) {
        guide = ExplainedLine(
            text: L10n.text("For paces, try a 12-minute time trial: after a warm-up, on flat ground, rested and in "
                + "mild weather, run as far as you can in 12 minutes at an even, hard effort. Then mark the run "
                + "here. How well a 12-minute test fits running was not verified."),
            evidence: RunningIntensity.timeTrialEvidence
        )
        noCandidatesText = L10n.text("No recent run of 10 to 15 minutes to mark yet.")
        self.candidates = candidates.map { run in
            let kilometres = format.number(run.distanceMeters / 1_000, maxFractionDigits: 2)
            let time = format.minutesAndSeconds(Int((run.elapsedSeconds ?? run.durationSeconds).rounded()))
            let mark = RunMark(run)
            return Candidate(
                id: "\(mark.source.rawValue)-\(mark.id)-\(mark.startedAt.timeIntervalSince1970)",
                title: L10n.format("{1} · {2} km in {3}", date(CalendarDay(run.startedAt, calendar: calendar)),
                                   kilometres, time),
                mark: mark
            )
        }
    }
}
