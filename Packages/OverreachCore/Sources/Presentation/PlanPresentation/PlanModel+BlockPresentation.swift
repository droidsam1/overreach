import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

extension PlanModel {
    public var next: NextBlockState? {
        guard let suggestion else { return nil }
        let when = suggestion.switchInWeeks == 0
            ? L10n.text("now")
            : L10n.format("in {1} weeks", suggestion.switchInWeeks)
        return NextBlockState(
            headline: L10n.format(
                "Optional {1} block {2}, for {3}–{4} weeks.", suggestion.next.displayName, when,
                suggestion.nextLengthWeeks.lowerBound, suggestion.nextLengthWeeks.upperBound
            ),
            continuation: suggestion.continuation.map {
                L10n.format("Continue {1} if it is working for you.", $0.displayName.lowercased())
            },
            reasons: suggestion.reasons.map { ExplainedLine(text: $0.text, evidence: $0.evidence) }
        )
    }

    public var findingLines: [ExplainedLine] {
        findings.map { finding in
            let supporting: EvidenceReference? = if case .lowVolume = finding {
                ProgressionEvidence.volumeDoseResponse
            } else {
                nil
            }
            return ExplainedLine(
                text: finding.text(names: exerciseNames), evidence: finding.evidence, supporting: supporting
            )
        }
    }

    public var lastDeloadSummary: String? {
        weeksSinceDeload.map {
            if lastRecoveryKind == .detectedBreak, profile.countsBreaksAutomatically {
                switch $0 {
                case 0: return L10n.text("Last strength rest period less than a week ago")
                case 1: return L10n.text("Last strength rest period 1 week ago")
                default: return L10n.format("Last strength rest period {1} weeks ago", $0)
                }
            }
            return switch $0 {
            case 0: L10n.text("Last deload less than a week ago")
            case 1: L10n.text("Last deload 1 week ago")
            default: L10n.format("Last deload {1} weeks ago", $0)
            }
        }
    }

    public var hasRecoveryHistory: Bool { weeksSinceDeload != nil || !deloads.isEmpty }

    public var pendingDeloadRows: [DeloadQuestionRow] {
        recentDeloadQuestions.map(questionRow)
    }

    public var olderDeloadRows: [DeloadQuestionRow] {
        deloads.reversed().filter { $0.needsConfirmation && !recentDeloadQuestions.contains($0) }.map(questionRow)
    }

    private func questionRow(_ period: DetectedDeload) -> DeloadQuestionRow {
        DeloadQuestionRow(
            id: DeloadRow.Identifier(start: period.start, discipline: period.discipline),
            details: DeloadQuestionDetails(period: period, calendar: calendar)
        )
    }

    public var deloadRows: [DeloadRow] {
        deloads.reversed().filter { !$0.needsConfirmation }.map { period in
            let text: String
            switch (period.reason, period.discipline) {
            case (.noTraining, .strength): text = L10n.text("No strength workouts recorded")
            case (.noTraining, .running): text = L10n.text("No runs recorded")
            case (.noTraining, nil): text = L10n.text("No training recorded")
            case (.easyRuns, _): text = L10n.text("Only light running recorded")
            case (.reducedStrength, _): text = L10n.text("Strength training load was well below usual or planned")
            }
            return DeloadRow(
                id: DeloadRow.Identifier(start: period.start, discipline: period.discipline),
                start: period.start.startDate(in: calendar), end: period.end.startDate(in: calendar),
                reason: ExplainedLine(text: text, evidence: period.evidence)
            )
        }
    }

    public var planRows: [PlanRow] {
        plan.enumerated().map { index, block in
            PlanRow(
                id: index,
                title: block.focus?.displayName ?? (block.isTaper
                    ? L10n.text("Competition taper") : L10n.text("Optional low-stress week")),
                isDeload: block.isDeload,
                start: block.start.startDate(in: calendar),
                weeks: block.weeks
            )
        }
    }

    /// "Hypertrophy (detected)"; `nil` without training.
    public var currentBlockTitle: String? {
        currentBlock.map { $0.focus.displayName + ($0.isDeclared ? "" : " " + L10n.text("(detected)")) }
    }

    public var currentBlockStart: Date? { currentBlock?.start.startDate(in: calendar) }
}
