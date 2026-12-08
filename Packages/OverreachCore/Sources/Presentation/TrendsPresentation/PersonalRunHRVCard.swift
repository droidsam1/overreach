import Analytics
import Foundation
import PresentationKit

/// An observation from past runs, shown only when Analytics has enough comparable bouts.
public struct PersonalRunHRVCard: Hashable, Sendable {
    public let summary: String
    public let spread: String
    public let coverage: String
    public let screening: String
    public let limitation: String
    public let evidence: String

    public init(_ finding: PersonalRunHRVResponse.Finding, format: Format) {
        let percent = FloatingPointFormatStyle<Double>.Percent()
            .precision(.fractionLength(0...1)).sign(strategy: .always()).locale(format.locale)
        summary = L10n.format(
            "Median HRV change from the morning of the run to the next morning was {1}.",
            (finding.medianPercentChange / 100).formatted(percent)
        )
        spread = L10n.format(
            "The middle half of observed changes ranged from {1} to {2}.",
            (finding.lowerQuartilePercentChange / 100).formatted(percent),
            (finding.upperQuartilePercentChange / 100).formatted(percent)
        )
        coverage = L10n.format(
            "Based on {1} Garmin runs in the last {2} days.",
            format.number(Double(finding.count), maxFractionDigits: 0), String(PersonalRunHRVResponse.windowDays)
        )
        screening = L10n.text(
            "Compared overnight Garmin HRV (RMSSD) around runs of 30–45 minutes at similar effort, "
                + "with similar sleep and no other runs or lifts logged nearby."
        )
        limitation = L10n.text("Other factors, such as unrecorded training or stress, could explain these changes.")
        evidence = L10n.format("Evidence: {1}", finding.evidence.level.displayName)
    }
}
